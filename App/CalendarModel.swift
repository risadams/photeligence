import Albums
import EventKit
import Foundation
import Observation

/// Events from the owner's calendars, for naming albums. There's no code here, or anywhere in the app, that changes a calendar.
/// Events stay in memory. Each device uses its own calendars, so none of this is shared either.
@MainActor @Observable
final class CalendarModel {
    enum Access { case notAsked, allowed, denied }

    struct Source: Identifiable, Equatable {
        var id: String
        var name: String
        /// Whose it is: iCloud, or an account. Two calendars are often both called Home.
        var account: String
    }

    private(set) var isOn: Bool
    private(set) var access = CalendarModel.currentAccess
    private(set) var sources: [Source] = []
    private(set) var leftOut: Set<String>
    /// Called when there may be something different to suggest.
    @ObservationIgnored var changed: (() async -> Void)?

    @ObservationIgnored private let defaults = UserDefaults.standard
    /// Kept, because it only says when something changes for as long as it's around.
    @ObservationIgnored private var store: EKEventStore?
    @ObservationIgnored private var loading: (years: ClosedRange<Int>, task: Task<[CalendarEvent], Never>)?
    @ObservationIgnored private var waiting: Task<Void, Never>?

    init() {
        isOn = defaults.bool(forKey: "usesCalendar")
        leftOut = Set(defaults.stringArray(forKey: "calendarsLeftOut") ?? [])
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.calendarChanged() }
        }
    }

    private static var currentAccess: Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: .notAsked
        case .fullAccess: .allowed
        // Being allowed to add events doesn't let anyone see them.
        default: .denied
        }
    }

    /// Stays off if the owner says no when the system asks.
    func use(_ on: Bool) async {
        if on {
            if access == .notAsked { _ = try? await EKEventStore().requestFullAccessToEvents() }
            access = Self.currentAccess
            guard access == .allowed else { return }
        }
        isOn = on
        defaults.set(on, forKey: "usesCalendar")
        loading = nil
        if !on { (store, sources) = (nil, []) }
        listSources()
    }

    func leaveOut(_ source: Source, _ isOut: Bool) {
        if isOut { leftOut.insert(source.id) } else { leftOut.remove(source.id) }
        defaults.set(leftOut.sorted(), forKey: "calendarsLeftOut")
        loading = nil
    }

    /// As if the app had just been installed.
    func startOver() async {
        await use(false)
        leftOut = []
        defaults.removeObject(forKey: "calendarsLeftOut")
    }

    /// Permission can change in Settings while the app is away.
    func checkAccess() {
        let before = access
        access = Self.currentAccess
        if access != before { loading = nil }
        listSources()
    }

    /// What was on while these photos were taken. Empty when this is off. Looked up once, until the calendar changes.
    func events(from first: Date, to last: Date) async -> [CalendarEvent] {
        guard isOn, access == .allowed else { return [] }
        let calendar = Proposer.calendar
        // A camera with a dead battery thinks it's 1970. Nobody's calendar goes back that far.
        let end = calendar.component(.year, from: min(last, .now)), start = max(calendar.component(.year, from: first), end - 40)
        guard start <= end else { return [] }
        if loading?.years != start...end {
            let (years, leftOut) = (start...end, leftOut)
            loading = (years, Task.detached(priority: .userInitiated) { Self.load(years, leavingOut: leftOut, calendar) })
        }
        let found = await loading?.task.value ?? []
        // It may have been turned off meanwhile.
        return isOn ? found : []
    }

    private func calendarChanged() {
        guard isOn else { return }
        // A sync reports changes one after another.
        waiting?.cancel()
        waiting = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, isOn else { return }
            loading = nil
            listSources()
            await changed?()
        }
    }

    private func listSources() {
        guard isOn, access == .allowed else { return }
        let store = store ?? EKEventStore()
        self.store = store
        sources = store.calendars(for: .event).filter(Self.isTheirs).map { Source(id: $0.calendarIdentifier, name: $0.title, account: $0.source?.title ?? "") }
            .sorted { ($0.account, $0.name) < ($1.account, $1.name) }
    }

    /// Not the birthdays from Contacts, and not public holidays, moon phases or a team's games.
    nonisolated private static func isTheirs(_ calendar: EKCalendar) -> Bool { calendar.type != .birthday && calendar.type != .subscription }

    nonisolated private static func load(_ years: ClosedRange<Int>, leavingOut: Set<String>, _ calendar: Calendar) -> [CalendarEvent] {
        let store = EKEventStore()
        let calendars = store.calendars(for: .event).filter { isTheirs($0) && !leavingOut.contains($0.calendarIdentifier) }
        // No calendars would mean all of them.
        guard !calendars.isEmpty else { return [] }
        var found = Set<CalendarEvent>()
        // A year at a time, because Calendar cuts a longer stretch short at four.
        for year in years {
            guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)), let end = calendar.date(byAdding: .year, value: 1, to: start) else { continue }
            for event in store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: calendars)) {
                guard event.status != .canceled, event.attendees?.first(where: \.isCurrentUser)?.participantStatus != .declined, let title = event.title, let from = event.startDate, let to = event.endDate else { continue }
                let place = event.structuredLocation?.geoLocation?.coordinate
                found.insert(CalendarEvent(title: title, start: from, end: to, isAllDay: event.isAllDay, spot: place.map { Spot($0.latitude, $0.longitude) }))
            }
        }
        return Array(found)
    }
}
