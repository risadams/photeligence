#if os(iOS)
import SwiftUI

/// Everything that can be changed, on one page. The Mac keeps these beside what they change, where there's room.
struct SettingsView: View {
    var isSheet = false
    @Environment(LibraryModel.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var library = library
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Settings").font(.title).accessibilityAddTraits(.isHeader)
                        Spacer()
                        if isSheet {
                            Button("Close", systemImage: "xmark") { dismiss() }
                                .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Color.inkMute).frame(width: 44, height: 44).contentShape(.rect)
                                .accessibilityIdentifier("close").padding(.trailing, -12)
                        }
                    }
                    .padding(EdgeInsets(top: isSheet ? 14 : 0, leading: 0, bottom: 10, trailing: 0))
                    section("Reading") {
                        ProgressLine(done: library.done, total: library.total)
                        HStack {
                            Text("\(library.done.formatted()) of \(library.total.formatted()) photos").font(.count).foregroundStyle(Color.inkMute)
                            Spacer()
                            if library.readiness == .ready, library.done < library.total || library.facesDone < library.total {
                                Button(library.wantsReading ? "Pause" : "Resume") { library.wantsReading.toggle() }.buttonStyle(.quiet).accessibilityIdentifier("pause")
                            }
                        }
                        Text(library.readingStatus).font(.small).foregroundStyle(Color.inkSoft).accessibilityIdentifier("status")
                        Toggle("Only while charging", isOn: $library.onlyWhileCharging).frame(minHeight: 44)
                        Toggle("Download what's only in iCloud", isOn: $library.downloads).frame(minHeight: 44)
                        if library.skipped > 0 { note("\(library.skipped.formatted()) skipped this time, mostly because there's no copy on this device. I'll try them again.") }
                        note("Trips and places don't need this. Holidays and activities do, so I start with the holiday seasons. Reading stops when you leave the app, and picks up where it stopped.")
                    }
                    section("Faces") {
                        FaceSettings(isBrief: true)
                        FacePrivacy(isBrief: true)
                    }
                    section("Calendar") { CalendarSettings() }
                    if SharingModel.isSetUp { section("Your devices") { SharingSettings(sharing: library.sharing) } }
                    section("Your data") { DeleteEverything() }
                    Color.paperEdge.frame(height: 1)
                    Link(destination: Site.help) { row("Get help", "arrow.up.right") }
                        .buttonStyle(.plain).accessibilityIdentifier("get help")
                    Color.paperEdge.frame(height: 1)
                    Link(destination: Site.privacy) { row("Privacy policy", "arrow.up.right") }
                        .buttonStyle(.plain).accessibilityIdentifier("privacy policy")
                    Color.paperEdge.frame(height: 1)
                    NavigationLink {
                        AboutView().background(Color.paper.ignoresSafeArea()).toolbarVisibility(.visible, for: .navigationBar)
                    } label: {
                        row("About and credits", "chevron.right")
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("about")
                }
                .frame(maxWidth: 560, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, isSheet ? 20 : 40)
                .frame(maxWidth: .infinity, alignment: isSheet ? .center : .leading)
            }
            .background(Color.paper)
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.paperEdge.frame(height: 1).padding(.bottom, 6)
            Text(title).font(.heading).accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.bottom, 16)
    }

    private func row(_ title: String, _ icon: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Image(systemName: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.inkMute).accessibilityHidden(true)
        }
        .frame(minHeight: 56).contentShape(.rect)
    }

    private func note(_ text: String) -> some View { Text(text).font(.small).foregroundStyle(Color.inkMute) }
}
#endif
