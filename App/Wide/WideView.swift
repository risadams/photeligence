import Albums
import SwiftUI

/// The Mac and iPad: a sidebar, and a wall of proposals that makes use of the space.
struct WideView: View {
    enum Screen: Hashable {
        case search, proposals, kind(Proposal.Kind), people, duplicates, reading, album(String)
        /// Describing an album, or changing the words of one described before.
        case new(UUID)
    }

    @Environment(LibraryModel.self) private var library
    @State private var screen = Screen.proposals
    /// The proposal that's open, on top of the screen it was opened from.
    @State private var opened: String?
    /// Where it was in line, so that the next one is still known once it's dealt with.
    @State private var place = 0
    /// The photo that's open, on top of everything else.
    @State private var looking: Viewer.Look?
    @State private var isTagging = false
    @State private var describe = Describer()
    /// What the page for a new album was opened for.
    @State private var asked: Describer.Request?
    @State private var viewer = Viewer()
    @AppStorage("listHidden") private var isHidden = false

    #if os(macOS)
    /// The window's buttons sit in the middle of this strip.
    private let strip: CGFloat = 32
    private let edge: (shown: CGFloat, hidden: CGFloat, back: CGFloat) = (208, 76, 128)
    #else
    private let strip: CGFloat = 44
    private let edge: (shown: CGFloat, hidden: CGFloat, back: CGFloat) = (204, 28, 84)
    #endif

    var body: some View {
        HStack(spacing: 0) {
            if !isHidden {
                Sidebar(screen: screen, openKind: openKind) { screen = $0; (opened, looking) = (nil, nil) }
                    .padding(.top, strip + 12)
                    .frame(width: 256)
                    .background(Color.paperWarm.ignoresSafeArea())
                Color.paperEdge.frame(width: 1).ignoresSafeArea()
            }
            ZStack {
                detail
                    .padding(.top, strip + 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .top) { if opened != nil { steps } }
                    // Still there underneath, with whatever was being decided.
                    .disabled(looking != nil)
                    .accessibilityHidden(looking != nil)
                if let looking {
                    PhotoPage(photo: Binding { self.looking?.photo ?? looking.photo } set: { self.looking?.photo = $0 }, line: looking.line, isWriting: $isTagging)
                        .padding(.top, strip + 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .top) { photoSteps(looking) }
                        .arrowKeys { by in
                            guard let look = self.looking, let index = look.line.firstIndex(of: look.photo), look.line.indices.contains(index + by) else { return }
                            self.looking?.photo = look.line[index + by]
                        }
                        .background(Color.paper.ignoresSafeArea())
                }
            }
        }
        .overlay(alignment: .topLeading) { sidebarButton }
        #if os(macOS)
        .ignoresSafeArea(edges: .top)
        #endif
        .background(Color.paper.ignoresSafeArea())
        .onChange(of: describe.request) {
            guard let request = describe.request else { return }
            (opened, looking) = (nil, nil)
            // One that's been started isn't thrown away for asking twice.
            if case .new = screen, request.isBlank, asked?.isBlank == true { return }
            asked = request
            screen = .new(request.id)
        }
        .onChange(of: viewer.look) { looking = viewer.look }
        .onChange(of: viewer.search) {
            screen = .search
            (opened, looking) = (nil, nil)
        }
        .environment(describe)
        .environment(viewer)
        .focusedSceneValue(describe)
        .focusedSceneValue(viewer)
    }

    /// Back to the photos if there are any, or else to the list of what's still being looked for.
    private func show(_ proposal: String?) {
        screen = proposal == nil ? .kind(.described) : .proposals
        if let proposal { open(proposal) }
    }

    @ViewBuilder private var detail: some View {
        if let opened {
            if let proposal = library.proposals.first(where: { $0.id == opened }) {
                OpenAlbum(proposal: proposal).id(opened)
            } else if let item = library.outcome(of: opened) {
                SettledPage(item: item, next: upNext, open: open) { self.opened = nil }
            } else {
                Text("This proposal has changed. Pick it again from the wall.").foregroundStyle(Color.inkMute)
            }
        } else {
            switch screen {
            case .search: SearchPage()
            case .proposals: Wall(kind: nil, open: open) { screen = .people }
            case .kind(let kind): Wall(kind: kind, open: open) { screen = .people }.id(kind)
            case .people: PeopleWall(open: open) { screen = .album($0) }
            case .duplicates: DuplicatesView()
            case .reading:
                #if os(macOS)
                ReadingView()
                #else
                SettingsView()
                #endif
            case .album(let id): AlbumInPhotos(id: id, open: open).id(id)
            case .new(let id):
                let wish = asked?.wish.flatMap { old in library.wishes.first { $0.id == old.id } }
                NewAlbum(wish: wish, start: asked, done: show) {
                    if let album = wish.flatMap(library.album) { screen = .album(album); return }
                    screen = .proposals
                    if let wish, library.proposals.contains(where: { $0.id == wish.id }) { open(wish.id) }
                }
                .id(id)
            }
        }
    }

    private var sidebarButton: some View {
        Button { isHidden.toggle() } label: {
            Image(systemName: "sidebar.leading").font(.system(size: 15)).foregroundStyle(Color.inkMute).frame(width: max(40, strip), height: strip).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .keyboardShortcut("s", modifiers: [.command, .control])
        .help(isHidden ? "Show the sidebar" : "Hide the sidebar")
        .accessibilityLabel(isHidden ? "Show the sidebar" : "Hide the sidebar")
        // At the sidebar's far edge, or just right of the window's buttons.
        .padding(.leading, isHidden ? edge.hidden : edge.shown)
        #if os(iOS)
        // An iPad window has buttons of its own, but only when it isn't full screen.
        .containerCornerOffset(.leading)
        #endif
    }

    /// Back to where this was opened from, and on to the ones beside it.
    private var steps: some View {
        HStack(spacing: 0) {
            Button { opened = nil } label: {
                HStack(spacing: 6) { Image(systemName: "chevron.left").font(.system(size: 12, weight: .medium)); Text(backTo).font(.small) }
                    .foregroundStyle(Color.rose).frame(height: strip).contentShape(.rect)
            }
            .keyboardShortcut("[", modifiers: .command)
            .accessibilityIdentifier("back")
            Spacer()
            if let index = line.firstIndex(where: { $0.id == opened }) {
                step("chevron.left", "Previous proposal", to: index - 1)
                Text("\(index + 1) of \(line.count)").font(.count).foregroundStyle(Color.inkMute)
                step("chevron.right", "Next proposal", to: index + 1)
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, isHidden ? edge.back : 40)
        .padding(.trailing, 28)
        #if os(iOS)
        .containerCornerOffset(.leading)
        #endif
    }

    /// Back to the page underneath, and on to the photos beside this one.
    private func photoSteps(_ look: Viewer.Look) -> some View {
        HStack(spacing: 0) {
            Button { looking = nil } label: {
                HStack(spacing: 6) { Image(systemName: "chevron.left").font(.system(size: 12, weight: .medium)); Text("Back").font(.small) }
                    .foregroundStyle(Color.rose).frame(height: strip).contentShape(.rect)
            }
            .keyboardShortcut("[", modifiers: .command)
            .accessibilityIdentifier("leave photo")
            Spacer()
            if look.line.count > 1, let index = look.line.firstIndex(of: look.photo) {
                step("chevron.left", "Previous photo", isOn: index > 0) { looking?.photo = look.line[index - 1] }.arrowKey(.leftArrow, isOff: isTagging)
                Text("\(index + 1) of \(look.line.count)").font(.count).foregroundStyle(Color.inkMute)
                step("chevron.right", "Next photo", isOn: index < look.line.count - 1) { looking?.photo = look.line[index + 1] }.arrowKey(.rightArrow, isOff: isTagging)
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, isHidden ? edge.back : 40)
        .padding(.trailing, 28)
        #if os(iOS)
        .containerCornerOffset(.leading)
        #endif
    }

    private func step(_ symbol: String, _ label: String, to index: Int) -> some View {
        step(symbol, label, isOn: line.indices.contains(index)) { open(line[index].id) }
    }

    private func step(_ symbol: String, _ label: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.rose).frame(width: max(36, strip), height: strip).contentShape(.rect)
        }
        .disabled(!isOn)
        .opacity(isOn ? 1 : 0.35)
        .help(label)
        .accessibilityLabel(label)
    }

    private var backTo: String {
        switch screen {
        case .proposals: "All proposals"
        case .kind(let kind): kind.plural
        case .people: "People"
        case .album, .reading, .new, .duplicates, .search: "Back"
        }
    }

    private var openKind: Proposal.Kind? {
        guard let opened else { return nil }
        return (library.proposals.first { $0.id == opened } ?? library.outcome(of: opened)?.proposal)?.kind
    }

    /// The proposals on the screen this one was opened from, in the order they're shown there.
    private var line: [Proposal] {
        switch screen {
        case .kind(let kind): library.proposals.filter { $0.kind == kind }
        case .people: library.strangers + library.proposals.filter { $0.kind == .person && !$0.isStranger }
        default: library.strangers + library.proposals.filter { !$0.isStranger }
        }
    }

    /// What to look at after one is dealt with: the ones behind it, then from the top.
    private var upNext: [Proposal] {
        let start = min(place, line.count)
        return Array(line[start...] + line[..<start])
    }

    private func open(_ id: String) {
        place = line.firstIndex { $0.id == id } ?? 0
        opened = id
    }
}

private struct Sidebar: View {
    var screen: WideView.Screen
    var openKind: Proposal.Kind?
    var go: (WideView.Screen) -> Void
    @Environment(LibraryModel.self) private var library
    @Environment(Describer.self) private var describe
    #if os(macOS)
    private let height: (main: CGFloat, kind: CGFloat) = (38, 32)
    private let hasSettings = false
    #else
    private let height: (main: CGFloat, kind: CGFloat) = (44, 44)
    private let hasSettings = true
    #endif

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    Button { describe() } label: {
                        HStack(spacing: 10) {
                            Text("New album").font(.text.weight(.medium)).foregroundStyle(isDescribing ? Color.ink : .rose)
                            Spacer(minLength: 0)
                            Image(systemName: "pencil.line").font(.system(size: 14)).foregroundStyle(isDescribing ? Color.ink : .rose)
                        }
                        .frame(minHeight: height.main)
                    }
                    .buttonStyle(SidebarRow(isHere: isDescribing)).accessibilityIdentifier("sidebar New album")
                    Button { go(.search) } label: {
                        HStack(spacing: 10) {
                            Text("Search").font(.text.weight(.medium))
                            Spacer(minLength: 0)
                            Image(systemName: "magnifyingglass").font(.system(size: 14)).foregroundStyle(Color.inkMute)
                        }
                        .frame(minHeight: height.main)
                    }
                    .buttonStyle(SidebarRow(isHere: here == .search)).accessibilityIdentifier("sidebar Search").padding(.bottom, 8)
                    row(.proposals, "Proposals", count: library.proposals.count).keyboardShortcut("1")
                    ForEach(kinds, id: \.self) { kind in
                        row(.kind(kind), kind.plural, count: library.proposals.count { $0.kind == kind }, tone: kind.tone)
                    }
                    row(.people, "People", count: library.proposals.count { $0.kind == .person }).keyboardShortcut("2")
                    row(.duplicates, "Duplicates", count: library.lookalikes.count { !library.isKept($0) }).keyboardShortcut("4")
                    if !library.made.isEmpty {
                        Text("In Photos").font(.small).foregroundStyle(Color.inkMute).padding(EdgeInsets(top: 20, leading: 12, bottom: 4, trailing: 12))
                            .accessibilityAddTraits(.isHeader)
                        ForEach(library.made) { album in
                            Button { go(.album(album.id)) } label: {
                                HStack(spacing: 10) {
                                    AssetImage(id: album.cover ?? "", points: 34).frame(width: 34, height: 34).clipShape(.rect(cornerRadius: 5))
                                    Text(album.title).font(.small).foregroundStyle(Color.inkSoft).lineLimit(2)
                                    Spacer(minLength: 0)
                                    Text(album.count.formatted()).font(.count).foregroundStyle(Color.inkMute)
                                }
                                .frame(minHeight: 44)
                            }
                            .buttonStyle(SidebarRow(isHere: here == .album(album.id)))
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(alignment: .leading, spacing: 4) {
                Button { go(.reading) } label: { progress(library.readingStatus, library.done) }
                    .buttonStyle(SidebarRow(isHere: here == .reading && !hasSettings)).keyboardShortcut("3").accessibilityIdentifier("reading")
                if library.faces.isOn {
                    Button { go(.people) } label: { progress(library.facesStatus, library.facesDone, tone: .moss) }.buttonStyle(SidebarRow(isHere: false))
                }
                #if os(iOS)
                // An iPad has no menu bar to keep these in.
                Button { go(.reading) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "slider.horizontal.3").foregroundStyle(Color.inkMute)
                        Text("Settings")
                        Spacer(minLength: 0)
                    }
                    .font(.custom("Fraunces", size: 16, relativeTo: .body)).frame(minHeight: 44)
                }
                .buttonStyle(SidebarRow(isHere: here == .reading)).accessibilityIdentifier("settings")
                #endif
            }
            .padding(12)
        }
    }

    /// Kinds with something to look at. The one that's open stays, even when its last proposal is dealt with.
    private var kinds: [Proposal.Kind] {
        [.described, .trip, .place, .holiday, .activity].filter { kind in
            here == .kind(kind) || library.proposals.contains { $0.kind == kind } || (kind == .described && !library.stillLooking.isEmpty)
        }
    }

    private var isDescribing: Bool { if case .new = here { true } else { false } }

    private var here: WideView.Screen {
        switch openKind {
        case .person: .people
        case .extras: .duplicates
        case let kind?: .kind(kind)
        case nil: screen
        }
    }

    private func row(_ target: WideView.Screen, _ name: String, count: Int, tone: Color? = nil) -> some View {
        Button { go(target) } label: {
            HStack(spacing: 10) {
                if let tone { Circle().fill(tone).frame(width: 9, height: 9).padding(.leading, 4) }
                Text(name).font(tone == nil ? .text.weight(.medium) : .custom("Fraunces", size: 16, relativeTo: .body))
                    .foregroundStyle(tone == nil || here == target ? Color.ink : Color.inkSoft)
                Spacer(minLength: 0)
                if count > 0 { Text(count.formatted()).font(.count).foregroundStyle(Color.inkMute) }
            }
            .frame(minHeight: tone == nil ? height.main : height.kind)
        }
        .buttonStyle(SidebarRow(isHere: here == target))
        .accessibilityIdentifier("sidebar \(name)")
    }

    private func progress(_ status: String, _ done: Int, tone: Color = .teal) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(status).font(.custom("Fraunces", size: 14, relativeTo: .subheadline)).foregroundStyle(Color.inkSoft)
            if library.hasLooked, done < library.total {
                ProgressLine(done: done, total: library.total, tone: tone)
                Text("\(done.formatted()) of \(library.total.formatted())").font(.count).foregroundStyle(Color.inkMute)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }
}

private struct SidebarRow: ButtonStyle {
    var isHere: Bool
    @State private var isOver = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .background(Color.paperDeep.opacity(isHere ? 1 : isOver || configuration.isPressed ? 0.55 : 0), in: .rect(cornerRadius: 8))
            .contentShape(.rect)
            .onHover { isOver = $0 }
            .accessibilityAddTraits(isHere ? .isSelected : [])
    }
}

private extension View {
    /// The Mac's way, on the button itself.
    @ViewBuilder func arrowKey(_ key: KeyEquivalent, isOff: Bool) -> some View {
        #if os(macOS)
        keyboardShortcut(isOff ? nil : .init(key, modifiers: []))
        #else
        self
        #endif
    }

    /// The iPad's. Its first arrow press only wakes up the system's own way of moving around by keyboard,
    /// so a shortcut on a button never hears about that one.
    @ViewBuilder func arrowKeys(step: @escaping (Int) -> Void) -> some View {
        #if os(iOS)
        background { ArrowKeys(step: step).accessibilityHidden(true) }
        #else
        self
        #endif
    }
}

#if os(iOS)
/// Has the keyboard whenever no text box does, to hear the left and right arrows before the system uses them.
private struct ArrowKeys: UIViewRepresentable {
    var step: (Int) -> Void

    func makeUIView(context: Context) -> Listener { Listener() }
    func updateUIView(_ view: Listener, context: Context) { view.step = step }

    final class Listener: UIView {
        var step: (Int) -> Void = { _ in }
        private var turn: Task<Void, Never>?

        override var canBecomeFirstResponder: Bool { true }
        override var keyCommands: [UIKeyCommand]? {
            [("Previous photo", #selector(back), UIKeyCommand.inputLeftArrow), ("Next photo", #selector(on), UIKeyCommand.inputRightArrow)].map { title, action, key in
                let command = UIKeyCommand(title: title, action: action, input: key)
                command.wantsPriorityOverSystemBehavior = true
                return command
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard window != nil else { turn?.cancel(); return }
            NotificationCenter.default.addObserver(self, selector: #selector(typingEnded), name: UITextField.textDidEndEditingNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(typingEnded), name: UITextView.textDidEndEditingNotification, object: nil)
            listen(after: .zero)
        }

        override func resignFirstResponder() -> Bool {
            defer { listen(after: .milliseconds(300)) }
            return super.resignFirstResponder()
        }

        /// A box can let go and want it right back, as the one for tags does, so this waits its turn.
        private func listen(after pause: Duration) {
            turn?.cancel()
            turn = Task { [weak self] in
                try? await Task.sleep(for: pause)
                guard !Task.isCancelled, let self, window != nil, !isFirstResponder, !(UIResponder.current is UITextInput) else { return }
                becomeFirstResponder()
            }
        }

        @objc private func typingEnded() { listen(after: .milliseconds(300)) }
        @objc private func back() { step(-1) }
        @objc private func on() { step(1) }
    }
}

private extension UIResponder {
    private static weak var found: UIResponder?
    /// Whatever has the keyboard.
    static var current: UIResponder? {
        found = nil
        UIApplication.shared.sendAction(#selector(answer), to: nil, from: nil, for: nil)
        return found
    }
    @objc private func answer() { UIResponder.found = self }
}
#endif
