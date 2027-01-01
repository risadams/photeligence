import SwiftUI

/// Whether albums can be suggested from the calendar, and from which ones.
struct CalendarSettings: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        let calendar = library.calendar
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Suggest albums from my calendar", isOn: Binding(get: { calendar.isOn }, set: { on in Task { await library.useCalendar(on) } }))
                .frame(minHeight: 44).accessibilityIdentifier("use calendar")
            Text(calendar.isOn
                ? "An event needs a few photos before it's worth an album. Your calendar is never changed, and your events stay on this device."
                : "Finds photos from things you had planned, like a recital or a weekend with friends, and uses their names. Your calendar is never changed.")
                .font(.small).foregroundStyle(Color.inkMute)
            if calendar.access == .denied {
                Text("This device doesn't let Photeligence see your calendar. You can allow it in Settings, under Privacy & Security.")
                    .font(.small).foregroundStyle(Color.inkSoft).accessibilityIdentifier("calendar denied")
            } else if calendar.isOn {
                Text(news).font(.small).foregroundStyle(Color.inkSoft).accessibilityIdentifier("calendar news")
                // With one calendar, the switch above is all there is to choose.
                if calendar.sources.count > 1 {
                    Text("Calendars").font(.text.weight(.medium)).padding(.top, 10).accessibilityAddTraits(.isHeader)
                    ForEach(calendar.sources) { source in
                        Toggle(isOn: Binding(get: { !calendar.leftOut.contains(source.id) }, set: { isIn in Task { await library.leaveOut(source, !isIn) } })) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(source.name)
                                if !source.account.isEmpty { Text(source.account).font(.small).foregroundStyle(Color.inkMute) }
                            }
                        }
                        .frame(minHeight: 44).accessibilityIdentifier("calendar \(source.name)")
                    }
                }
            }
        }
    }

    /// So that turning it on doesn't look like nothing happened.
    private var news: String {
        switch library.proposals.count(where: { $0.kind == .event }) {
        case 0: "Nothing to suggest from it right now."
        case 1: "One suggestion came from it."
        case let count: "\(count.formatted()) suggestions came from it."
        }
    }
}
