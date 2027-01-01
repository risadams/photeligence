import Albums
import Faces
import SwiftUI

/// One proposal: its photos laid out day by day, with the decision beside them.
struct OpenAlbum: View {
    var proposal: Proposal
    @Environment(LibraryModel.self) private var library
    @State private var draft: Draft
    @State private var chapters: [Chapter] = []
    /// Chapters showing every photo.
    @State private var full: Set<Date> = []
    @State private var isWorking = false
    @FocusState private var isNaming: Bool

    init(proposal: Proposal) {
        self.proposal = proposal
        _draft = State(initialValue: Draft(proposal))
    }

    var body: some View {
        GeometryReader { space in
            let width = space.size.width - 80
            if width >= 780 {
                // Each side scrolls by itself, so the decision stays in view however long the album is.
                HStack(alignment: .top, spacing: 0) {
                    ScrollView { photos(columns: width - 360 >= 664 ? 2 : 1).padding(EdgeInsets(top: 4, leading: 40, bottom: 40, trailing: 40)) }
                    ScrollView { decision.padding(EdgeInsets(top: 4, leading: 0, bottom: 40, trailing: 40)) }.frame(width: 360)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) { decision; photos(columns: width >= 664 ? 2 : 1) }
                        .padding(EdgeInsets(top: 4, leading: 40, bottom: 40, trailing: 40))
                }
            }
        }
        // A Mac puts the cursor in the first field it finds, with the whole name selected. One stray key would replace it.
        .defaultFocus($isNaming, false)
        .onAppear { if !proposal.isStranger { Task { isNaming = false } } }
        .onChange(of: proposal.title) { old, new in if draft.title == old { draft.title = new } }
        .onChange(of: proposal.sure, initial: true) { chapters = proposal.chapters(taken: library.taken) }
    }

    // MARK: Photos

    private func photos(columns: Int) -> some View {
        LazyVStack(alignment: .leading, spacing: 26) {
            ForEach(rows(columns), id: \.first?.id) { row in
                HStack(alignment: .top, spacing: 24) {
                    ForEach(row) { chapter($0) }
                    // Keeps the last one the same size as the rest.
                    if row.count < columns, !row.allSatisfy(isFull) { Color.clear.frame(maxWidth: .infinity, maxHeight: 0) }
                }
            }
        }
    }

    /// Side by side, except that one showing all its photos gets a row to itself.
    private func rows(_ columns: Int) -> [[Chapter]] {
        chapters.reduce(into: []) { rows, chapter in
            if let last = rows.last, last.count < columns, !isFull(chapter), !last.contains(where: isFull) {
                rows[rows.count - 1].append(chapter)
            } else {
                rows.append([chapter])
            }
        }
    }

    private func isFull(_ chapter: Chapter) -> Bool { chapters.count == 1 || full.contains(chapter.id) }

    private func chapter(_ chapter: Chapter) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(chapter.name).font(.heading).accessibilityAddTraits(.isHeader)
                Spacer()
                if chapters.count > 1, chapter.photos.count > 4 {
                    Button(isFull(chapter) ? "Show fewer" : "Show all \(chapter.photos.count.formatted())") { full.formSymmetricDifference([chapter.id]) }.buttonStyle(.quiet)
                }
            }
            .frame(minHeight: 44)
            if isFull(chapter) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 220), spacing: 6)], spacing: 6) {
                    ForEach(chapter.photos, id: \.self) { PhotoTile(id: $0, points: 220, line: proposal.sure, draft: $draft).aspectRatio(4 / 3, contentMode: .fit).clipShape(.rect(cornerRadius: 6)) }
                }
            } else {
                Collage(rows: 3, lead: 2.4) {
                    ForEach(chapter.photos.spread(4), id: \.self) { PhotoTile(id: $0, points: $0 == chapter.photos.spread(4).first ? 420 : 160, line: proposal.sure, draft: $draft) }
                }
                .frame(height: 310)
                .clipShape(.rect(cornerRadius: 10))
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Decision

    private var decision: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(proposal.kindPhrase).font(.hand).foregroundStyle(proposal.tone)
                if let face = proposal.face { FaceImage(face: face).frame(width: 120, height: 120).padding(.bottom, 6) }
                if proposal.addsTo == nil {
                    TextField(proposal.isStranger ? "Who's this?" : "Album name", text: $draft.title, axis: .vertical)
                        .font(.title).textFieldStyle(.plain).focused($isNaming).padding(.bottom, 8)
                        .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
                        .naming(isPerson: proposal.isStranger)
                        .accessibilityLabel(proposal.isStranger ? "Their name" : "Album name")
                        .accessibilityIdentifier("title")
                } else {
                    Text(proposal.title).font(.title)
                }
            }
            if proposal.isStranger, let guess = library.faces.guesses[proposal.id], guess != draft.title {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Looks like \(guess) in your Contacts.").accessibilityIdentifier("guess")
                    Button("Use this name") { draft.title = guess }.buttonStyle(.quiet).accessibilityIdentifier("use guess")
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Reason(proposal: proposal, draft: draft)
                ChangeWords(proposal: proposal)
            }
            if let same = library.sameAlbum(for: proposal, draft) {
                Text("You already have an album called \(same.title). These photos will go in it. If this is someone else, use a different name.")
                    .font(.small).foregroundStyle(Color.inkSoft).accessibilityIdentifier("same name")
            }
            VStack(alignment: .leading, spacing: 6) {
                Button(library.approveLabel(for: proposal, draft)) { act { await library.approve(proposal, title: draft.name(for: proposal), ids: draft.chosen(from: proposal)) } }
                    .buttonStyle(.primary)
                    .disabled(draft.chosen(from: proposal).isEmpty || draft.name(for: proposal).isEmpty)
                    .accessibilityIdentifier("approve")
                Button(proposal.isStranger ? "I don't know them" : "Not this one") { act { await library.dismiss(proposal) } }
                    .buttonStyle(.quiet).accessibilityIdentifier("dismiss")
            }
            .disabled(isWorking)
            if !proposal.unsure.isEmpty {
                Color.paperEdge.frame(height: 1)
                Doubts(proposal: proposal, draft: $draft)
            }
            if proposal.isStranger {
                Color.paperEdge.frame(height: 1)
                ForgetButton(person: proposal)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Two quick clicks mustn't make two albums.
    private func act(_ work: @escaping () async -> Void) {
        guard !isWorking else { return }
        isWorking = true
        Task {
            await work()
            isWorking = false
        }
    }
}

extension Proposal {
    var kindPhrase: String {
        guard addsTo == nil else { return kindName }
        return kind == .described ? kindName : [.activity, .event].contains(kind) ? "an \(kindName)" : "a \(kindName)"
    }
}

/// What came of a proposal, and what's next.
struct SettledPage: View {
    var item: LibraryModel.Settled
    var next: [Proposal]
    var open: (String) -> Void
    var close: () -> Void

    var body: some View {
        GeometryReader { space in
            let isWide = space.size.width >= 860
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 48)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 24))
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    layout {
                        if item.wentIn, !item.ids.isEmpty { InkedPrints(ids: item.ids, width: isWide ? min(600, space.size.width * 0.52) : 420) }
                        words.frame(maxWidth: 460, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isWide ? .center : .leading)
                    if !next.isEmpty { others }
                }
                .padding(EdgeInsets(top: 0, leading: 40, bottom: 40, trailing: 40))
                .frame(minHeight: space.size.height)
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 16) {
            if item.wentIn { Text("it's in Photos").font(.hand).foregroundStyle(item.proposal.tone) }
            Text(item.proposal.shownTitle).font(.custom("Fraunces", size: 48, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
            Text(item.message).foregroundStyle(Color.inkSoft).accessibilityIdentifier("outcome")
            HStack(spacing: 24) {
                if let first = next.first {
                    Button("Next proposal") { open(first.id) }.buttonStyle(.primary).accessibilityIdentifier("next")
                } else {
                    Button("All proposals", action: close).buttonStyle(.primary)
                }
                UndoButton(item: item)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var others: some View {
        VStack(alignment: .leading, spacing: 12) {
            Color.paperEdge.frame(height: 1)
            Text("Still to look at").font(.heading).accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 32) {
                ForEach(next.prefix(3)) { proposal in
                    Button { open(proposal.id) } label: { ProposalRow(proposal: proposal).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.buttonStyle(.plain)
                }
            }
        }
    }
}
