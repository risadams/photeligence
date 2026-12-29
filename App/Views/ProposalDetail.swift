import Albums
import SwiftUI

struct ProposalDetail: View {
    var proposal: Proposal

    @Environment(LibraryModel.self) private var library
    @State private var title = ""
    @State private var leftOut: Set<String> = []
    @State private var addedIn: Set<String> = []
    @State private var showsAll = false
    @State private var isWorking = false

    private var chosen: [String] {
        proposal.sure.filter { !leftOut.contains($0) } + proposal.unsure.map(\.id).filter(addedIn.contains)
    }
    private var shown: [String] { showsAll ? proposal.sure : Array(proposal.sure.prefix(12)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(proposal.kindName).font(.hand).foregroundStyle(proposal.tone).rotationEffect(.degrees(-1.5), anchor: .leading)
                    if proposal.addsTo == nil {
                        TextField("Album name", text: $title, axis: .vertical)
                            .font(.display).textFieldStyle(.plain).accessibilityIdentifier("title")
                    } else {
                        Text(proposal.title).font(.display)
                    }
                    Text(proposal.reason).foregroundStyle(Color.inkSoft)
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
                            Button(addedIn.contains(doubt.id) ? "Take it out" : "Add it") { addedIn.formSymmetricDifference([doubt.id]) }
                                .buttonStyle(.quiet)
                        }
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
        .onAppear { if title.isEmpty { title = proposal.title } }
    }

    @ViewBuilder private var choices: some View {
        Button("Not this one") { act { await library.dismiss(proposal) } }.buttonStyle(.quiet).accessibilityIdentifier("dismiss")
        Button(approveLabel) { act { await library.approve(proposal, title: name, ids: chosen) } }
            .buttonStyle(.primary)
            .disabled(chosen.isEmpty)
            .accessibilityIdentifier("approve")
    }

    private var name: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? proposal.title : trimmed
    }

    private var approveLabel: String {
        let photos = "\(chosen.count) photo\(chosen.count == 1 ? "" : "s")"
        return proposal.addsTo == nil ? "Create album with \(photos)" : "Add \(photos)"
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
        let isOut = leftOut.contains(id)
        return Button { leftOut.formSymmetricDifference([id]) } label: {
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
            Text(item.proposal.title).font(.display)
            Text(message).foregroundStyle(Color.inkSoft).accessibilityIdentifier("outcome")
            Button(undoLabel) {
                isWorking = true
                Task {
                    await library.undo(item)
                    isWorking = false
                }
            }
            .buttonStyle(.quiet).disabled(isWorking).accessibilityIdentifier("undo")
        }
    }

    private var message: String {
        switch item.outcome {
        case .created(let count): "Album created with \(count) photo\(count == 1 ? "" : "s"). If you use iCloud Photos, it will reach your other devices too."
        case .added(let count): "Added \(count) photo\(count == 1 ? "" : "s") to the album."
        case .dismissed: "Dismissed. Photos wasn't touched, and I won't suggest this one again."
        }
    }

    private var undoLabel: String {
        switch item.outcome {
        case .created: "Undo, remove the album"
        case .added: "Undo, take them out"
        case .dismissed: "Bring it back"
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
