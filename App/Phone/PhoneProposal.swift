#if os(iOS)
import Albums
import Faces
import SwiftUI

/// A proposal, or what came of it, with the ones beside it a tap away.
struct PhoneProposal: View {
    @State var id: String
    /// The kind the list was showing, so stepping along stays inside it.
    var kind: Proposal.Kind?
    var zoom: Namespace.ID?

    @Environment(LibraryModel.self) private var library
    @Environment(\.dismiss) private var dismiss
    /// Where it was in line, so that the next one is still known once it's dealt with.
    @State private var place = 0

    var body: some View {
        Group {
            if let proposal = library.proposals.first(where: { $0.id == id }) {
                PhoneAlbum(proposal: proposal).id(id)
            } else if let item = library.outcome(of: id) {
                PhoneSettled(item: item, next: upNext.first.map { next in { id = next.id } }) { dismiss() }
            } else {
                Text("This proposal has changed. Go back and pick it again.").foregroundStyle(Color.inkMute).padding(24).frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .toolbar {
            if let index = line.firstIndex(where: { $0.id == id }), line.count > 1 {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Previous proposal", systemImage: "chevron.left") { id = line[index - 1].id }.disabled(index == 0)
                    Text("\(index + 1) of \(line.count)").font(.count).foregroundStyle(Color.inkSoft).fixedSize()
                    Button("Next proposal", systemImage: "chevron.right") { id = line[index + 1].id }.disabled(index == line.count - 1)
                }
            }
        }
        // The system's back button and these sit on glass, over photos. Ink reads better there than rose.
        .tint(.ink)
        .onChange(of: id, initial: true) { place = line.firstIndex { $0.id == id } ?? 0 }
        .modifier(Zooms(id: id, from: zoom))
    }

    private var line: [Proposal] { library.proposals.filter { !$0.isStranger && (kind == nil || $0.kind == kind) } }

    /// The ones behind it, then from the top.
    private var upNext: [Proposal] {
        let start = min(place, line.count)
        return Array(line[start...] + line[..<start])
    }

    private struct Zooms: ViewModifier {
        var id: String
        var from: Namespace.ID?

        func body(content: Content) -> some View {
            if let from { content.navigationTransition(.zoom(sourceID: id, in: from)) } else { content }
        }
    }
}

/// The photos, and the decision within a thumb's reach.
private struct PhoneAlbum: View {
    var proposal: Proposal
    @Environment(LibraryModel.self) private var library
    @Environment(\.verticalSizeClass) private var height
    @State private var draft: Draft
    @State private var isWorking = false

    init(proposal: Proposal) {
        self.proposal = proposal
        _draft = State(initialValue: Draft(proposal))
    }

    var body: some View {
        GeometryReader { space in
            // On its side, the camera takes a bite out of the page. Photos can go under it, and words can't.
            let margin = 20 + space.safeAreaInsets.leading
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    cover
                    words.padding(.horizontal, margin)
                    PhoneChapters(proposal: proposal, draft: $draft, margin: margin)
                    if !proposal.unsure.isEmpty { Doubts(proposal: proposal, draft: $draft).padding(.horizontal, margin) }
                }
                .padding(.bottom, 24)
            }
            .ignoresSafeArea(edges: [.top, .horizontal])
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { decision }
        .onChange(of: proposal.title) { old, new in if draft.title == old { draft.title = new } }
        .tint(.rose)
    }

    /// Fades into the paper at the top, where the clock is.
    private var cover: some View {
        AssetImage(id: proposal.sure.spread(3).first ?? "", points: 420)
            .frame(height: height == .compact ? 190 : 318)
            .overlay(alignment: .top) {
                LinearGradient(colors: [.paper.opacity(0.88), .paper.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 120)
            }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(proposal.kindName).font(.hand).foregroundStyle(proposal.tone)
            HStack(spacing: 14) {
                if let face = proposal.face { FaceImage(face: face).frame(width: 64, height: 64) }
                if proposal.addsTo == nil {
                    TextField("Album name", text: $draft.title, axis: .vertical)
                        .font(.title).textFieldStyle(.plain).padding(.bottom, 6)
                        .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
                        .naming(isPerson: false)
                        .accessibilityLabel("Album name")
                        .accessibilityIdentifier("title")
                } else {
                    Text(proposal.title).font(.title).accessibilityAddTraits(.isHeader)
                }
            }
            Reason(proposal: proposal, draft: draft).padding(.top, 6)
            ChangeWords(proposal: proposal)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var decision: some View {
        let layout = height == .compact ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 2))
        return layout {
            Button(library.approveLabel(for: proposal, draft)) { act { await library.approve(proposal, title: draft.name(for: proposal), ids: draft.chosen(from: proposal)) } }
                .buttonStyle(.primaryWide)
                .disabled(draft.chosen(from: proposal).isEmpty || draft.name(for: proposal).isEmpty)
                .accessibilityIdentifier("approve")
            Button("Not this one") { act { await library.dismiss(proposal) } }.buttonStyle(.quiet).accessibilityIdentifier("dismiss")
        }
        .disabled(isWorking)
        .padding(EdgeInsets(top: 10, leading: 20, bottom: 0, trailing: 20))
        .frame(maxWidth: .infinity)
        .background(Color.paper.ignoresSafeArea())
        .overlay(alignment: .top) { Color.paperEdge.frame(height: 1) }
    }

    /// Two quick taps mustn't make two albums.
    private func act(_ work: @escaping () async -> Void) {
        guard !isWorking else { return }
        isWorking = true
        Task {
            await work()
            isWorking = false
        }
    }
}

/// A proposal's photos from edge to edge, day by day, or by month or year.
struct PhoneChapters: View {
    var proposal: Proposal
    @Binding var draft: Draft
    /// Around the words. The photos go from edge to edge.
    var margin: CGFloat = 20
    @Environment(LibraryModel.self) private var library
    @State private var chapters: [Chapter] = []
    /// Chapters showing every photo.
    @State private var full: Set<Date> = []

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            ForEach(Array(chapters.enumerated()), id: \.element.id) { index, chapter in
                let isFull = chapters.count == 1 || full.contains(chapter.id)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(chapter.name).font(.heading).accessibilityAddTraits(.isHeader)
                        Spacer()
                        if chapters.count > 1, chapter.photos.count > 4 {
                            Button(isFull ? "Show fewer" : "Show all \(chapter.photos.count.formatted())") { full.formSymmetricDifference([chapter.id]) }.buttonStyle(.quiet)
                        }
                    }
                    .frame(minHeight: 44)
                    .padding(.horizontal, margin)
                    if isFull {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 118, maximum: 200), spacing: 3)], spacing: 3) {
                            ForEach(chapter.photos, id: \.self) { PhotoTile(id: $0, points: 200, line: proposal.sure, draft: $draft).aspectRatio(1, contentMode: .fit) }
                        }
                    } else {
                        let some = chapter.photos.spread(4)
                        Collage(rows: 3, lead: 2.3, isFlipped: !index.isMultiple(of: 2), gap: 3) {
                            ForEach(some, id: \.self) { PhotoTile(id: $0, points: $0 == some.first ? 320 : 150, line: proposal.sure, draft: $draft) }
                        }
                        .frame(height: 270)
                    }
                }
            }
        }
        .onChange(of: proposal.sure, initial: true) { chapters = proposal.chapters(taken: library.taken) }
    }
}

/// What came of it. An album that was just made gets the wash, which starts out pale and inks in.
private struct PhoneSettled: View {
    var item: LibraryModel.Settled
    var next: (() -> Void)?
    var close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var height
    @State private var isInked = false

    var body: some View {
        GeometryReader { space in
            let whole = space.size.height + space.safeAreaInsets.top, side = space.safeAreaInsets.leading
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if item.wentIn, !item.ids.isEmpty {
                        wash(space.size.width + side + space.safeAreaInsets.trailing, height == .compact ? 200 : min(500, whole * 0.56))
                    } else {
                        Color.clear.frame(height: space.safeAreaInsets.top + 24)
                    }
                    words.padding(.horizontal, side)
                }
                .frame(minHeight: whole, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .ignoresSafeArea(edges: [.top, .horizontal])
        }
        .tint(.rose)
    }

    private func wash(_ width: CGFloat, _ tall: CGFloat) -> some View {
        // However wide the page is, the prints stay in a pile.
        let ids = item.ids.spread(3), pile = min(width, tall * 1.6), small = min(pile * 0.44, tall * 0.42)
        return Color.clear
            .overlay(alignment: .bottom) { Image(.washTop).resizable().scaledToFill().opacity(isInked || reduceMotion ? 1 : 0.16) }
            .clipped()
            .overlay {
                ZStack {
                    if ids.count > 2 {
                        photo(ids[1], small, -7).offset(x: -pile * 0.24, y: -tall * 0.1)
                        photo(ids[2], small, 6).offset(x: pile * 0.24, y: -tall * 0.06)
                    }
                    photo(ids[0], small * 1.46, -1.5).offset(y: ids.count > 2 ? tall * 0.2 : tall * 0.08)
                }
            }
            .frame(width: width, height: tall)
            .accessibilityHidden(true)
            .onAppear { withAnimation(.easeInOut(duration: 1.2).delay(0.25)) { isInked = true } }
    }

    private func photo(_ id: String, _ width: CGFloat, _ tilt: Double) -> some View {
        Print(tilt: tilt) { AssetImage(id: id, points: width) }.frame(width: width)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            if item.wentIn { Text("it's in Photos").font(.hand).foregroundStyle(item.proposal.tone) }
            Text(item.proposal.shownTitle).font(.custom("Fraunces", size: 40, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader).padding(.top, 2)
            Text(item.message).foregroundStyle(Color.inkSoft).padding(.top, 12).accessibilityIdentifier("outcome")
            Spacer(minLength: 28)
            VStack(spacing: 2) {
                if let next {
                    Button("Next proposal", action: next).buttonStyle(.primaryWide).accessibilityIdentifier("next")
                } else {
                    Button("All proposals", action: close).buttonStyle(.primaryWide).accessibilityIdentifier("all")
                }
                UndoButton(item: item)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(EdgeInsets(top: 0, leading: 24, bottom: 8, trailing: 24))
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
#endif
