import SwiftUI

@main
struct PhoteligenceApp: App {
    @State private var library = LibraryModel()
    @Environment(\.scenePhase) private var phase

    init() { Font.registerAll() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .font(.text)
                .foregroundStyle(Color.ink)
                .tint(.rose)
                .toggleStyle(.switch)
        }
        .onChange(of: phase, initial: true) {
            if phase == .active { Task { await library.start() } }
            if phase == .background { Task { await library.share() } }
        }
        #if os(macOS)
        .defaultSize(width: 1180, height: 800)
        .windowStyle(.hiddenTitleBar)
        #endif
    }
}

struct RootView: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        @Bindable var library = library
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
        .background(Color.paper.ignoresSafeArea())
        .alert("Heads up", isPresented: Binding(get: { library.problem != nil }, set: { if !$0 { library.problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(library.problem ?? "")
        }
    }
}
