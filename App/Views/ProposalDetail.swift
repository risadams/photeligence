import Albums
import Faces
import SwiftUI

/// What the owner is choosing about a proposal, before they say yes.
struct Draft {
    var title: String
    var leftOut: Set<String> = []
    var addedIn: Set<String> = []

    init(_ proposal: Proposal) { title = proposal.title }

    func chosen(from proposal: Proposal) -> [String] {
        proposal.sure.filter { !leftOut.contains($0) } + proposal.unsure.map(\.id).filter(addedIn.contains)
    }

    /// Empty only for a person nobody has named.
    func name(for proposal: Proposal) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? proposal.title : trimmed
    }
}

extension Proposal {
    var isStranger: Bool { kind == .person && addsTo == nil }
    var photoCount: String { "\(sure.count.formatted()) \(addsTo == nil ? "" : "new ")photo\(sure.count == 1 ? "" : "s")" }
}

extension LibraryModel {
    /// The album this name already has, when a person is being named.
    func sameAlbum(for proposal: Proposal, _ draft: Draft) -> Decision? { proposal.isStranger ? personAlbum(named: draft.title) : nil }

    func approveLabel(for proposal: Proposal, _ draft: Draft) -> String {
        let count = draft.chosen(from: proposal).count
        let photos = "\(count.formatted()) photo\(count == 1 ? "" : "s")"
        return proposal.addsTo == nil && sameAlbum(for: proposal, draft) == nil ? "Create album with \(photos)" : "Add \(photos)"
    }
}

extension LibraryModel.Settled {
    var message: String {
        switch outcome {
        case .created(let count): "Album created with \(count) photo\(count == 1 ? "" : "s"). If you use iCloud Photos, it will reach your other devices too."
        case .added(let count): "Added \(count) photo\(count == 1 ? "" : "s") to the album."
        case .dismissed where proposal.kind == .person && proposal.addsTo == nil: "Skipped. Photos wasn't touched. I'll ask again if they turn up in more photos."
        case .dismissed: "Dismissed. Photos wasn't touched, and I won't suggest this one again."
        case .forgotten: "They won't be grouped. What I'd measured about this face is deleted here, and your other devices delete theirs."
        }
    }

    var undoLabel: String {
        switch outcome {
        case .created: "Undo, remove the album"
        case .added: "Undo, take them out"
        case .dismissed: "Bring it back"
        case .forgotten: ""
        }
    }
}

#if os(iOS)
struct ProposalDetail: View {
    var proposal: Proposal

    @Environment(LibraryModel.self) private var library
    @State private var draft: Draft
    @State private var showsAll = false
    @State private var isWorking = false

    init(proposal: Proposal) {
        self.proposal = proposal
        _draft = State(initialValue: Draft(proposal))
    }

    private var chosen: [String] { draft.chosen(from: proposal) }
    private var name: String { draft.name(for: proposal) }
    private var shown: [String] { showsAll ? proposal.sure : Array(proposal.sure.prefix(12)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(proposal.kindName).font(.hand).foregroundStyle(proposal.tone).rotationEffect(.degrees(-1.5), anchor: .leading)
                    if let face = proposal.face { FaceImage(face: face).frame(width: 132, height: 132) }
                    if proposal.addsTo == nil {
                        if proposal.isStranger { Text("Who's this?").font(.display) }
                        TextField(proposal.isStranger ? "Their name" : "Album name", text: $draft.title, axis: .vertical)
                            .font(.display).textFieldStyle(.plain).accessibilityIdentifier("title")
                    } else {
                        Text(proposal.title).font(.display)
                    }
                    Text(proposal.reason).foregroundStyle(Color.inkSoft)
                    if proposal.isStranger, let guess = library.faces.guesses[proposal.id], guess != draft.title {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 14) { offer(guess) }
                            VStack(alignment: .leading, spacing: 0) { offer(guess) }
                        }
                    }
                    if let same = library.sameAlbum(for: proposal, draft) { Text("You already have an album called \(same.title). These photos will go in it. If this is someone else, use a different name.").font(.small).foregroundStyle(Color.inkSoft).accessibilityIdentifier("same name") }
                }
                FlowRow { ForEach(proposal.tags, id: \.self) { TagLabel(text: $0, tone: proposal.tone) } }

                HStack(alignment: .firstTextBaseline) {
                    Text("Sure about \(proposal.sure.count)").font(.heading).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if proposal.sure.count > 12 {
                        Button(showsAll ? "Show fewer" : "Show all \(proposal.sure.count)") { showsAll.toggle() }.buttonStyle(.quiet)
                    }
                }
                Text("Tap a photo to leave it out.").font(.small).foregroundStyle(Color.inkMute)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104, maximum: 200), spacing: 8)], spacing: 8) {
                    ForEach(Array(shown.enumerated()), id: \.element) { index, id in tile(id, index) }
                }

                if !proposal.unsure.isEmpty {
                    Text("Not sure about \(proposal.unsure.count)").font(.heading).padding(.top, 8).accessibilityAddTraits(.isHeader)
                    ForEach(proposal.unsure) { doubt in
                        HStack(spacing: 12) {
                            AssetImage(id: doubt.id, points: 80).frame(width: 80, height: 60).clipShape(.rect(cornerRadius: 6))
                            Text(doubt.reason).font(.small).foregroundStyle(Color.inkSoft)
                            Spacer(minLength: 0)
                            Button(draft.addedIn.contains(doubt.id) ? "Take it out" : "Add it") { draft.addedIn.formSymmetricDifference([doubt.id]) }
                                .buttonStyle(.quiet)
                        }
                    }
                }
                if proposal.isStranger {
                    VStack(alignment: .leading, spacing: 0) {
                        Button("Don't group this person") { act { await library.forget(proposal) } }.buttonStyle(.quiet).accessibilityIdentifier("forget")
                        Text("Deletes what I've measured about this face, on all your devices. That can't be undone. With nothing left to recognise them by, I may ask again if they turn up in \(People.fewestPhotos) new photos.").font(.small).foregroundStyle(Color.inkMute)
                    }
                }
            }
            .frame(maxWidth: 820, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { choices }
                VStack(spacing: 4) { choices }
            }
            .disabled(isWorking)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(Color.paperWarm.ignoresSafeArea())
            .overlay(alignment: .top) { Color.paperEdge.frame(height: 1) }
        }
    }

    @ViewBuilder private func offer(_ name: String) -> some View {
        Text("Looks like \(name) in your Contacts.").accessibilityIdentifier("guess")
        Button("Use this name") { draft.title = name }.buttonStyle(.quiet).accessibilityIdentifier("use guess")
    }

    @ViewBuilder private var choices: some View {
        Button(proposal.isStranger ? "I don't know them" : "Not this one") { act { await library.dismiss(proposal) } }.buttonStyle(.quiet).accessibilityIdentifier("dismiss")
        Button(library.approveLabel(for: proposal, draft)) { act { await library.approve(proposal, title: name, ids: chosen) } }
            .buttonStyle(.primary)
            .disabled(chosen.isEmpty || name.isEmpty)
            .accessibilityIdentifier("approve")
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

    private func tile(_ id: String, _ index: Int) -> some View {
        let isOut = draft.leftOut.contains(id)
        return Button { draft.leftOut.formSymmetricDifference([id]) } label: {
            AssetImage(id: id, points: 200)
                .aspectRatio(4 / 3, contentMode: .fill)
                .opacity(isOut ? 0.25 : 1)
                .overlay(alignment: .bottom) { if isOut { Text("left out").font(.small.italic()).padding(.bottom, 6) } }
                .clipShape(.rect(cornerRadius: 6))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Photo \(index + 1) of \(proposal.sure.count)")
        .accessibilityValue(isOut ? "Left out" : "In the album")
        .accessibilityIdentifier("photo")
    }
}

struct SettledDetail: View {
    var item: LibraryModel.Settled
    @Environment(LibraryModel.self) private var library
    @State private var isWorking = false

    var body: some View {
        Page {
            if item.wentIn, !item.ids.isEmpty { InkedPrints(ids: item.ids) }
            Text(item.proposal.shownTitle).font(.display)
            Text(item.message).foregroundStyle(Color.inkSoft).accessibilityIdentifier("outcome")
            if item.outcome != .forgotten { Button(item.undoLabel) {
                isWorking = true
                Task {
                    await library.undo(item)
                    isWorking = false
                }
            }
            .buttonStyle(.quiet).disabled(isWorking).accessibilityIdentifier("undo") }
        }
    }
}

/// Lays tags out in rows, wrapping when a row is full.
struct FlowRow: Layout {
    var gap: CGFloat = 7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let spots = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: spots.map(\.maxX).max() ?? 0, height: spots.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, spot) in zip(subviews, arrange(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + spot.minX, y: bounds.minY + spot.minY), proposal: ProposedViewSize(spot.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, tallest: CGFloat = 0
        return subviews.map { view in
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width { (x, y, tallest) = (0, y + tallest + gap, 0) }
            defer { x += size.width + gap; tallest = max(tallest, size.height) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}
#endif
