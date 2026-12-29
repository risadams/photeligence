#if os(macOS)
import Albums
import SwiftUI

/// The Mac's main window: a sidebar, and a wall of proposals that makes use of the space.
struct ProposalsView: View {
    enum Screen: Hashable { case proposals, kind(Proposal.Kind), people, reading, album(String) }

    @Environment(LibraryModel.self) private var library
    @State private var screen = Screen.proposals
    /// The proposal that's open, on top of the screen it was opened from.
    @State private var opened: String?
    /// Where it was in line, so that the next one is still known once it's dealt with.
    @State private var place = 0
    @AppStorage("listHidden") private var isHidden = false

    /// The window's buttons sit in the middle of this strip.
    private let strip: CGFloat = 32

    var body: some View {
        HStack(spacing: 0) {
            if !isHidden {
                Sidebar(screen: screen, openKind: openKind) { screen = $0; opened = nil }
                    .padding(.top, strip + 12)
                    .frame(width: 256)
                    .background(Color.paperWarm)
                Color.paperEdge.frame(width: 1)
            }
            detail
                .padding(.top, strip + 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) { if opened != nil { steps } }
        }
        .overlay(alignment: .topLeading) { sidebarButton }
        .ignoresSafeArea(edges: .top)
        .background(Color.paper.ignoresSafeArea())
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
            case .proposals: Wall(kind: nil, open: open) { screen = .people }
            case .kind(let kind): Wall(kind: kind, open: open) { screen = .people }.id(kind)
            case .people: PeopleWall(open: open) { screen = .album($0) }
            case .reading: ReadingView()
            case .album(let id): AlbumInPhotos(id: id, open: open).id(id)
            }
        }
    }

    private var sidebarButton: some View {
        Button { isHidden.toggle() } label: {
            Image(systemName: "sidebar.leading").font(.system(size: 15)).foregroundStyle(Color.inkMute).frame(width: 40, height: strip).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .keyboardShortcut("s", modifiers: [.command, .control])
        .help(isHidden ? "Show the sidebar" : "Hide the sidebar")
        .accessibilityLabel(isHidden ? "Show the sidebar" : "Hide the sidebar")
        // At the sidebar's far edge, or just right of the window's buttons.
        .padding(.leading, isHidden ? 76 : 208)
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
        .padding(.leading, isHidden ? 128 : 40)
        .padding(.trailing, 28)
    }

    private func step(_ symbol: String, _ label: String, to index: Int) -> some View {
        Button { open(line[index].id) } label: {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.rose).frame(width: 36, height: strip).contentShape(.rect)
        }
        .disabled(!line.indices.contains(index))
        .opacity(line.indices.contains(index) ? 1 : 0.35)
        .help(label)
        .accessibilityLabel(label)
    }

    private var backTo: String {
        switch screen {
        case .proposals: "All proposals"
        case .kind(let kind): kind.plural
        case .people: "People"
        case .album, .reading: "Back"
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
    var screen: ProposalsView.Screen
    var openKind: Proposal.Kind?
    var go: (ProposalsView.Screen) -> Void
    @Environment(LibraryModel.self) private var library

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    row(.proposals, "Proposals", count: library.proposals.count).keyboardShortcut("1")
                    ForEach(kinds, id: \.self) { kind in
                        row(.kind(kind), kind.plural, count: library.proposals.count { $0.kind == kind }, tone: kind.tone)
                    }
                    row(.people, "People", count: library.proposals.count { $0.kind == .person }).keyboardShortcut("2")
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
                    .buttonStyle(SidebarRow(isHere: here == .reading)).keyboardShortcut("3").accessibilityIdentifier("reading")
                if library.faces.isOn {
                    Button { go(.people) } label: { progress(library.facesStatus, library.facesDone, tone: .moss) }.buttonStyle(SidebarRow(isHere: false))
                }
            }
            .padding(12)
        }
    }

    /// Kinds with something to look at. The one that's open stays, even when its last proposal is dealt with.
    private var kinds: [Proposal.Kind] {
        [.trip, .place, .holiday, .activity].filter { kind in here == .kind(kind) || library.proposals.contains { $0.kind == kind } }
    }

    private var here: ProposalsView.Screen {
        switch openKind {
        case .person: .people
        case let kind?: .kind(kind)
        case nil: screen
        }
    }

    private func row(_ target: ProposalsView.Screen, _ name: String, count: Int, tone: Color? = nil) -> some View {
        Button { go(target) } label: {
            HStack(spacing: 10) {
                if let tone { Circle().fill(tone).frame(width: 9, height: 9).padding(.leading, 4) }
                Text(name).font(tone == nil ? .text.weight(.medium) : .custom("Fraunces", size: 16, relativeTo: .body))
                    .foregroundStyle(tone == nil || here == target ? Color.ink : Color.inkSoft)
                Spacer(minLength: 0)
                if count > 0 { Text(count.formatted()).font(.count).foregroundStyle(Color.inkMute) }
            }
            .frame(minHeight: tone == nil ? 38 : 32)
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

extension Proposal.Kind {
    var plural: String {
        switch self {
        case .trip: "Trips"
        case .place: "Places"
        case .holiday: "Holidays"
        case .person: "People"
        case .activity: "Activities"
        }
    }
}

extension LibraryModel {
    /// People who don't have a name yet.
    var strangers: [Proposal] { proposals.filter(\.isStranger) }
}

extension [String] {
    /// A few that show what's in here, with the middle one first because that's the cover.
    func spread(_ most: Int) -> [String] {
        guard count > most, most > 1 else { return self }
        let picked = (0..<most).map { self[$0 * (count - 1) / (most - 1)] }
        return [picked[most / 2]] + picked[..<(most / 2)] + picked[(most / 2 + 1)...]
    }
}

/// One big picture with smaller ones stacked beside it.
struct Collage: Layout {
    /// How many small ones to a column.
    var rows = 2
    /// How much wider the big one is.
    var lead: CGFloat = 2
    private let gap: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let small = subviews.count - 1
        guard small >= 0 else { return }
        let columns = (small + rows - 1) / rows
        let unit = (bounds.width - gap * CGFloat(columns)) / (lead + CGFloat(columns))
        let big = columns == 0 ? bounds.width : unit * lead
        subviews[0].place(at: bounds.origin, proposal: .init(width: big, height: bounds.height))
        for index in 0..<small {
            let (column, row) = index.quotientAndRemainder(dividingBy: rows)
            let inColumn = CGFloat(min(rows, small - column * rows))
            let height = (bounds.height - gap * (inColumn - 1)) / inColumn
            let x = bounds.minX + big + gap + CGFloat(column) * (unit + gap)
            subviews[index + 1].place(at: CGPoint(x: x, y: bounds.minY + CGFloat(row) * (height + gap)), proposal: .init(width: unit, height: height))
        }
    }
}
#endif
