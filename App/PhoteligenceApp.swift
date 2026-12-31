import SwiftUI

@main
struct PhoteligenceApp: App {
    @State private var library = LibraryModel()
    @Environment(\.scenePhase) private var phase

    init() { Font.registerAll() }

    var body: some Scene {
        WindowGroup(id: "main") {
            RootView()
                .environment(library)
                .font(.text)
                .foregroundStyle(Color.ink)
                .tint(.rose)
                #if os(macOS)
                .toggleStyle(WideSwitch())
                #endif
        }
        .onChange(of: phase, initial: true) {
            if phase == .active { Task { await library.start() } }
            if phase == .background { Task { await library.share() } }
        }
        #if os(macOS)
        .defaultSize(width: 1340, height: 860)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        #endif
        .commands {
            CommandGroup(replacing: .newItem) { NewAlbumButton() }
            CommandGroup(after: .pasteboard) { SearchButton() }
            CommandGroup(replacing: .help) { Link("Photeligence Help", destination: Site.help) }
            #if os(macOS)
            CommandGroup(replacing: .appInfo) { AboutButton() }
            #endif
        }

        #if os(macOS)
        Window("About Photeligence", id: "about") {
            AboutView()
                .environment(library)
                .font(.text)
                .foregroundStyle(Color.ink)
                .tint(.rose)
                .frame(width: 560, height: 640)
                .background(Color.paper.ignoresSafeArea())
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        #endif
    }
}

struct RootView: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        Group {
            if library.readiness == .unsupportedDevice {
                UnsupportedView()
            } else {
                switch library.access {
                case .notAsked: StartView()
                case .limited, .denied: AccessView(limited: library.access == .limited)
                case .full: ProposalsView()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if os(macOS)
        .frame(minWidth: 820, minHeight: 560)
        #endif
        .background(Color.paper.ignoresSafeArea())
        .problemAlert(isHeld: library.isCovered)
    }
}

private struct ProblemAlert: ViewModifier {
    var isHeld: Bool
    @Environment(LibraryModel.self) private var library

    func body(content: Content) -> some View {
        content.alert("Heads up", isPresented: Binding(get: { library.problem != nil && !isHeld }, set: { if !$0, !isHeld { library.problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(library.problem ?? "")
        }
    }
}

extension View {
    /// Says what went wrong. Sheets need their own, because nothing can be shown from behind one.
    func problemAlert(isHeld: Bool = false) -> some View { modifier(ProblemAlert(isHeld: isHeld)) }
}

private struct NewAlbumButton: View {
    @FocusedValue(Describer.self) private var describe
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some View {
        Button("New Album") { describe?() }.keyboardShortcut("n").disabled(describe == nil)
        #if os(macOS)
        Button("New Window") { openWindow(id: "main") }.keyboardShortcut("n", modifiers: [.command, .option])
        #endif
    }
}

private struct SearchButton: View {
    @FocusedValue(Viewer.self) private var viewer
    var body: some View { Button("Search Photos") { viewer?.find() }.keyboardShortcut("f").disabled(viewer == nil) }
}

#if os(macOS)
/// A switch at the far edge of its row, as on an iPhone. The Mac's own sits right after its label, so a list of them looks ragged.
struct WideSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 16) {
            configuration.label
            Spacer(minLength: 0)
            Toggle(isOn: configuration.$isOn) { configuration.label }.labelsHidden().toggleStyle(.switch)
        }
    }
}

/// The credits have to be easy to find, and on a Mac this is where people look.
private struct AboutButton: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View { Button("About Photeligence") { openWindow(id: "about") } }
}
#endif
