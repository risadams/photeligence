import Albums
import Foundation
import Observation
import PhotoReading
import Sharing

/// Shares readings and decisions with the owner's other devices, through their own iCloud.
/// Photos aren't sent, only what was read from them and what was decided.
@MainActor @Observable
final class SharingModel {
    /// Set in the project's build settings. Without it, this copy of the app works on its own.
    static let container = (Bundle.main.object(forInfoDictionaryKey: "CloudContainer") as? String).flatMap { $0.isEmpty ? nil : $0 }
    static var isSetUp: Bool { container != nil }

    private(set) var status = Courier.Status.off
    var isOn: Bool {
        didSet {
            guard isOn != oldValue else { return }
            defaults.set(!isOn, forKey: "sharingOff")
            Task { isOn ? await changed?() : await courier?.stop() }
        }
    }

    /// Called when something arrives, and when sharing is switched on.
    @ObservationIgnored var changed: (() async -> Void)?

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let mailbox: Mailbox
    @ObservationIgnored private var courier: Courier?
    @ObservationIgnored private var isPosting = false
    @ObservationIgnored private var lastCheck = Date.distantPast

    init(folder: URL) {
        mailbox = Mailbox(folder: folder.appending(path: "sharing", directoryHint: .isDirectory))
        isOn = Self.isSetUp && !defaults.bool(forKey: "sharingOff")
        guard let container = Self.container else { return }
        let courier = Courier(container: container, mailbox: mailbox)
        self.courier = courier
        Task { [weak self] in
            for await news in courier.news { self?.hear(news) }
        }
    }

    /// A made-up name, so parcels don't carry the device's real one.
    private var device: String {
        if let name = defaults.string(forKey: "sharingDevice") { return name }
        let name = UUID().uuidString
        defaults.set(name, forKey: "sharingDevice")
        return name
    }

    /// Another device has been reading lately, so this one should start from the other end.
    var othersAreReading: Bool { defaults.double(forKey: "othersReadAt") > Date.now.timeIntervalSinceReferenceDate - 24 * 3600 }

    func start() async {
        guard isOn else { return }
        lastCheck = .now
        await courier?.start()
    }

    /// Looks for news, but doesn't keep anyone waiting for a slow connection.
    func checkQuickly() async {
        guard isOn, let courier, lastCheck.timeIntervalSinceNow < -20 else { return }
        lastCheck = .now
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await courier.check() }
            group.addTask { try? await Task.sleep(for: .seconds(4)) }
            await group.next()
            group.cancelAll()
        }
    }

    // MARK: Sending

    func send(readings: [String: SavedReading], decisions: [Decision], wishes: [Wish], settings: SharedSettings) async {
        guard isOn, let courier, !isPosting else { return }
        isPosting = true
        defer { isPosting = false }
        let unsent = await mailbox.unsent(readings: readings, decisions: decisions)
        let newSettings = await mailbox.isUnsent(settings) ? settings : nil
        let newWishes = await mailbox.unsent(wishes)
        guard !unsent.readings.isEmpty || !unsent.decisions.isEmpty || !newWishes.isEmpty || newSettings != nil else { return }
        let ids = Set(unsent.readings.map(\.id)).union(unsent.decisions.flatMap { $0.offered.union($0.added).union([$0.album].compactMap(\.self)) })
        let cloud = await Task.detached(priority: .utility) { PhotoLibrary.cloudIDs(for: Array(ids)) }.value

        // Anything iCloud can't name yet waits for next time.
        let decided = unsent.decisions.filter { $0.album == nil || cloud[$0.album!] != nil }
        let read = unsent.readings.filter { cloud[$0.id] != nil }
        do {
            // A device with an older version of the app can't open what's about described albums or rules, so each goes separately.
            let described = decided.filter { $0.kind == .described }, others = decided.filter { $0.kind != .described }
            if !others.isEmpty || newSettings != nil {
                var parcel = Parcel(device: device, readings: [], decisions: others, cloud: cloud)
                parcel.settings = newSettings
                try await mailbox.post(parcel, readings: [])
            }
            let words = newWishes.filter { $0.build == nil }, rules = newWishes.filter { $0.build != nil }
            if !described.isEmpty || !words.isEmpty {
                try await mailbox.post(Parcel(device: device, readings: [], decisions: described, wishes: words, cloud: cloud), readings: [])
            }
            if !rules.isEmpty { try await mailbox.post(Parcel(device: device, readings: [], decisions: [], wishes: rules, cloud: cloud), readings: []) }
            for start in stride(from: 0, to: read.count, by: 100) {
                let some = Array(read[start..<min(start + 100, read.count)])
                try await mailbox.post(Parcel(device: device, readings: some, decisions: [], cloud: cloud), readings: some.map(\.id))
            }
        } catch {
            status = .waiting
            return
        }
        await courier.sendWaiting()
    }

    // MARK: Receiving

    func open() async -> Mailbox.Delivery? {
        guard isOn else { return nil }
        return await mailbox.open { ids in PhotoLibrary.localIDs(for: ids) }
    }

    func finish(_ delivery: Mailbox.Delivery) async throws {
        if !delivery.opened.readings.isEmpty { defaults.set(Date.now.timeIntervalSinceReferenceDate, forKey: "othersReadAt") }
        try await mailbox.finish(delivery)
    }

    private func hear(_ news: Courier.News) {
        switch news {
        case .arrived: Task { await changed?() }
        case .status(let new):
            status = new
            if new == .stopped { isOn = false }
        }
    }

    var statusText: String {
        switch status {
        case .off: isOn ? "Connecting to iCloud" : "Off. This device works on its own."
        case .working: "Checking iCloud"
        case .upToDate(let date): "Last checked at \(date.formatted(date: .omitted, time: .shortened))"
        case .noAccount: "This device isn't signed in to iCloud, so nothing is shared."
        case .full: "Your iCloud storage is full, so nothing new is being shared."
        case .waiting: "Waiting for iCloud. It will try again by itself."
        case .stopped: "Sharing stopped, because your iCloud account or the app's data there changed. Turn it on to start again."
        }
    }
}
