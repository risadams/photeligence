#if os(iOS)
import Albums
import SwiftUI

/// The iPhone: three tabs and a search, with what's going on in a strip above them.
struct PhoneTabs: View {
    enum Place: Hashable { case proposals, people, photos, search }

    /// Somewhere to go inside a tab.
    enum Stop: Hashable {
        case proposal(String, from: Proposal.Kind?)
        case album(String)
        case duplicates
        case photo(Viewer.Look)
    }

    private enum Sheet: Identifiable {
        case settings
        case naming([String])
        case describing(Describer.Request)

        var id: String {
            switch self {
            case .settings: "settings"
            case .naming(let people): "naming \(people.first ?? "")"
            case .describing(let request): "describing \(request.id)"
            }
        }
    }

    @Environment(LibraryModel.self) private var library
    @State private var place = Place.proposals
    @State private var stops: [Place: [Stop]] = [:]
    @State private var sheet: Sheet?
    @State private var describe = Describer()
    @State private var viewer = Viewer()
    @Namespace private var zoom
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        TabView(selection: $place) {
            Tab("Proposals", systemImage: "rectangle.on.rectangle.angled", value: Place.proposals) {
                stack(.proposals, "Proposals") {
                    Feed(zoom: zoom, open: { go(.proposal($0, from: $1)) }, name: name, openDuplicates: { go(.duplicates) }) { sheet = .settings }
                }
            }
            Tab("People", systemImage: "person.2", value: Place.people) {
                stack(.people, "People") {
                    PhonePeople(open: { go(.proposal($0, from: .person)) }, showAlbum: { go(.album($0)) }, name: name) { sheet = .settings }
                }
            }
            Tab("In Photos", systemImage: "photo", value: Place.photos) {
                stack(.photos, "In Photos") { PhoneAlbums(show: { go(.album($0)) }) { sheet = .settings } }
            }
            Tab("Search", systemImage: "magnifyingglass", value: Place.search, role: .search) {
                stack(.search, "Search") { SearchPage(margin: 20, smallest: 110) { sheet = .settings } }
            }
        }
        // Rose means "tap this". The tab that's open is where you already are.
        .tint(.ink)
        .tabBarMinimizeBehavior(.onScrollDown)
        // On its side there's no height to spare for a strip, so the top of the page says it instead.
        .tabViewBottomAccessory(isEnabled: ProgressStrip.isNeeded(library) && height != .compact && (stops[place] ?? []).isEmpty && !viewer.isPicking) {
            ProgressStrip(prefersFaces: place == .people) { sheet = .settings }
        }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .settings: SettingsView(isSheet: true)
                case .naming(let people): NamingSheet(line: people)
                case .describing(let request): NewAlbum(wish: request.wish, start: request, isSheet: true, done: show) { self.sheet = nil }
                }
            }
            .tint(.rose)
            .presentationBackground(Color.paper)
            .problemAlert()
        }
        .onChange(of: sheet == nil, initial: true) { _, isClosed in library.isCovered = !isClosed }
        .onChange(of: describe.request) { if let request = describe.request { sheet = .describing(request) } }
        .onChange(of: viewer.look) { if let look = viewer.look { go(.photo(look)) } }
        .onChange(of: viewer.search) {
            stops[.search] = []
            place = .search
        }
        .environment(describe)
        .environment(viewer)
        .focusedSceneValue(describe)
        .focusedSceneValue(viewer)
    }

    private func stack(_ place: Place, _ title: String, @ViewBuilder content: () -> some View) -> some View {
        NavigationStack(path: Binding { stops[place] ?? [] } set: { stops[place] = $0 }) {
            content()
                .background(Color.paper.ignoresSafeArea())
                .navigationTitle(title)
                .toolbarVisibility(.hidden, for: .navigationBar)
                .navigationDestination(for: Stop.self) { stop in
                    Group {
                        switch stop {
                        case .proposal(let id, let kind): PhoneProposal(id: id, kind: kind, zoom: place == .proposals ? zoom : nil)
                        case .duplicates: DuplicatesView(margin: 20, smallest: 140)
                        case .photo(let look): PhonePhoto(photo: look.photo, line: look.line)
                        case .album(let id): AlbumInPhotos(id: id, open: { go(.proposal($0, from: .person)) }, margin: 20, smallest: 110)
                        }
                    }
                    .background(Color.paper.ignoresSafeArea())
                    .navigationTitle("")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarVisibility(.visible, for: .navigationBar)
                    .toolbarVisibility(.hidden, for: .tabBar)
                }
        }
        .tint(.rose)
    }

    private func go(_ stop: Stop) { stops[place, default: []].append(stop) }

    /// What was described: its photos, or the list it's now waiting in.
    private func show(_ proposal: String?) {
        sheet = nil
        place = .proposals
        guard let proposal else { stops[.proposals] = []; return }
        if case .proposal(proposal, _) = stops[.proposals]?.last { return }
        stops[.proposals] = [.proposal(proposal, from: nil)]
    }

    /// Asks about this person first, then the others who are waiting.
    private func name(_ id: String) {
        let people = library.strangers.map(\.id)
        guard let first = people.firstIndex(of: id) else { return }
        sheet = .naming(Array(people[first...] + people[..<first]))
    }
}

/// One photo, with the ones beside it a swipe or a tap away.
private struct PhonePhoto: View {
    @State var photo: String
    var line: [String]
    @State private var isWriting = false

    var body: some View {
        PhotoPage(photo: $photo, line: line, margin: 20, isWriting: $isWriting)
            .toolbar {
                if line.count > 1, let index = line.firstIndex(of: photo) {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button("Previous photo", systemImage: "chevron.left") { photo = line[index - 1] }.disabled(index == 0)
                        Text("\(index + 1) of \(line.count)").font(.count).foregroundStyle(Color.inkSoft).fixedSize()
                        Button("Next photo", systemImage: "chevron.right") { photo = line[index + 1] }.disabled(index == line.count - 1)
                    }
                }
            }
            .tint(.ink)
    }
}

/// What a tab opens with.
struct PhoneHeader: View {
    var title: String
    var note: String
    /// On the People tab, faces are the news.
    var prefersFaces = false
    var settings: () -> Void
    @Environment(LibraryModel.self) private var library
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let isFlat = height == .compact, hasProgress = isFlat && ProgressStrip.isNeeded(library)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 20) {
                Text(title).font(isFlat ? .title : .display).lineLimit(isFlat ? 1 : nil).accessibilityAddTraits(.isHeader)
                if hasProgress {
                    ProgressStrip(prefersFaces: prefersFaces, isInHeader: true, open: settings).frame(maxWidth: 330)
                } else if isFlat, !textSize.isAccessibilitySize {
                    Text(note).font(.small).foregroundStyle(Color.inkMute)
                }
                Spacer(minLength: 0)
                Button(action: settings) {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 19)).foregroundStyle(Color.inkMute).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("settings")
                .padding(.trailing, -10)
            }
            if !isFlat { Text(note).font(.small).foregroundStyle(Color.inkMute) }
        }
        .padding(.horizontal, 20)
        // There's no clock to clear on its side, so nothing else keeps this off the edge.
        .padding(.top, isFlat ? 8 : 0)
    }
}

extension View {
    /// Fades what scrolls up behind the clock into the paper, so the clock can be read.
    func fadesAtTheTop() -> some View {
        overlay {
            GeometryReader { space in
                LinearGradient(stops: [.init(color: .paper, location: 0.55), .init(color: .paper.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: space.safeAreaInsets.top + 6)
                    .ignoresSafeArea()
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// How reading or face matching is going. Above the tabs, where it shrinks when they do, or at the top of a sideways page.
struct ProgressStrip: View {
    /// On the People tab, faces are the news.
    var prefersFaces: Bool
    var isInHeader = false
    var open: () -> Void
    @Environment(LibraryModel.self) private var library
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    static func isNeeded(_ library: LibraryModel) -> Bool { library.hasLooked && (library.done < library.total || isMatching(library)) }

    private static func isMatching(_ library: LibraryModel) -> Bool { library.faces.isOn && library.facesDone < library.total }

    var body: some View {
        let isFaces = Self.isMatching(library) && (prefersFaces || library.done >= library.total)
        let done = isFaces ? library.facesDone : library.done
        let status = isFaces ? library.facesStatus : library.readingStatus
        let count = "\(done.formatted()) of \(library.total.formatted())"
        Button(action: open) {
            HStack(spacing: 11) {
                Circle().stroke(Color.paperEdge, lineWidth: 3.5)
                    .overlay {
                        Circle().trim(from: 0, to: library.total == 0 ? 0 : Double(done) / Double(library.total))
                            .stroke(isFaces ? Color.moss : .teal, style: .init(lineWidth: 3.5, lineCap: .round)).rotationEffect(.degrees(-90))
                    }
                    .frame(width: 20, height: 20)
                ViewThatFits(in: .horizontal) {
                    if placement != .inline { words(status, count) }
                    words(isFaces ? "Faces" : "Reading", count)
                    words(status, nil)
                    words(isFaces ? "Faces" : "Reading", nil)
                }
            }
            .padding(.horizontal, isInHeader ? 0 : 16)
            .frame(maxWidth: .infinity, minHeight: isInHeader ? 44 : nil, maxHeight: isInHeader ? nil : .infinity)
            // Glass alone lets a dark photo through, and then ink can't be read on it.
            .background(isInHeader ? .clear : Color.paper.opacity(0.8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(status), \(count) photos")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens settings")
        .accessibilityIdentifier("reading")
    }

    private func words(_ status: String, _ count: String?) -> some View {
        HStack(spacing: 10) {
            Text(status).font(.small).foregroundStyle(Color.ink)
            Spacer(minLength: 0)
            if let count { Text(count).font(.count).foregroundStyle(Color.inkMute) }
        }
        .lineLimit(1)
    }
}
#endif
