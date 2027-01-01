#if os(iOS)
import Albums
import SwiftUI

/// Every proposal, big enough to recognise. People to name come first.
struct Feed: View {
    var zoom: Namespace.ID
    var open: (String, Proposal.Kind?) -> Void
    var name: (String) -> Void
    var openDuplicates: () -> Void
    var settings: () -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(Describer.self) private var describe
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var kind: Proposal.Kind?
    @State private var width: CGFloat = 0

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 20) {
                    PhoneHeader(title: "Proposals", note: "Nothing goes into Photos until you say so.", settings: settings)
                    penLine
                    if !library.stillLooking.isEmpty { StillLooking().padding(.horizontal, 20) }
                    if !(library.strangers.isEmpty && library.justNamed.isEmpty) { faces }
                    if let news = library.duplicatesNews { duplicates(news) }
                    if kinds.count > 1 { filter.padding(.bottom, -12) }
                    if albums.isEmpty, library.strangers.isEmpty { NothingYet().padding(.horizontal, 20) }
                }
                ForEach(rows, id: \.first?.id) { row in
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(row) { PhoneCard(proposal: $0, isBig: row.count == 1, zoom: zoom) { open($0, kind) } }
                    }
                    .padding(.horizontal, 20)
                }
                if !answered.isEmpty { answers }
            }
            .padding(.bottom, 24)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .fadesAtTheTop()
        .onChange(of: kinds) { if let kind, !kinds.contains(kind) { self.kind = nil } }
    }

    private var albums: [Proposal] { library.proposals.filter { !$0.isStranger } }
    private var shown: [Proposal] { albums.filter { kind == nil || $0.kind == kind } }
    private var kinds: [Proposal.Kind] { [.described, .trip, .event, .place, .holiday, .activity, .person].filter { kind in albums.contains { $0.kind == kind } } }
    private var answered: [LibraryModel.Settled] { library.dealtWith.filter { !($0.proposal.face != nil && $0.wentIn) }.reversed() }

    /// One across the page, then two rows of two, and round again. On its side, a phone fits four.
    private var rows: [[Proposal]] {
        let across = textSize.isAccessibilitySize ? 1 : width >= 600 ? 4 : 2
        var rows: [[Proposal]] = [], rest = shown[...]
        while !rest.isEmpty {
            let row = rest.prefix(across == 2 && rows.count.isMultiple(of: 3) ? 1 : across)
            rows.append(Array(row))
            rest = rest.dropFirst(row.count)
        }
        return rows
    }

    /// Looks like somewhere to write, and opens a page for it.
    private var penLine: some View {
        Button { describe() } label: {
            HStack(spacing: 10) {
                Image(systemName: "pencil.line").font(.system(size: 17)).foregroundStyle(Color.rose)
                Text("Describe an album, or build a rule").foregroundStyle(Color.inkMute)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("describe")
        .padding(.horizontal, 20)
    }

    private var faces: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(library.facesTitle(most: 5)).font(.heading).accessibilityAddTraits(.isHeader).padding(.horizontal, 20)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 25) {
                    ForEach(library.strangers) { person in
                        Button { name(person.id) } label: {
                            FaceColumn(face: person.face) {
                                Text("Who's this?").font(.small.italic()).foregroundStyle(Color.rose)
                                Text(person.photoCount).font(.count).foregroundStyle(Color.inkMute)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("stranger")
                    }
                    ForEach(library.justNamed) { item in
                        FaceColumn(face: item.proposal.face) {
                            Text(item.proposal.shownTitle).font(.small.weight(.medium))
                            UndoButton(item: item, isShort: true)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 20, for: .scrollContent)
        }
    }

    private func duplicates(_ news: String) -> some View {
        Button(action: openDuplicates) {
            HStack(spacing: 14) {
                AssetImage(id: library.lookalikes.first { !library.isKept($0) }?.photos.last ?? "", points: 64).frame(width: 64, height: 64).clipShape(.rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Duplicates").font(.heading)
                    Text(news).font(.small).foregroundStyle(Color.inkMute).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.inkMute).accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("duplicates")
        .padding(.horizontal, 20)
    }

    private var filter: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 2) {
                choice(nil, "All", albums.count)
                ForEach(kinds, id: \.self) { kind in choice(kind, kind.plural, albums.count { $0.kind == kind }) }
            }
        }
        .scrollIndicators(.hidden)
        // Lines the word up with the page, not the shape behind it.
        .contentMargins(.horizontal, 8, for: .scrollContent)
    }

    private func choice(_ kind: Proposal.Kind?, _ name: String, _ count: Int) -> some View {
        let isOn = self.kind == kind
        return Button { self.kind = kind } label: {
            HStack(spacing: 7) {
                if let kind { Circle().fill(kind.tone).frame(width: 9, height: 9) }
                Text(name).font(isOn ? .small.weight(.medium) : .small).foregroundStyle(isOn ? Color.ink : .inkSoft)
                Text(count.formatted()).font(.count).foregroundStyle(isOn ? Color.inkSoft : .inkMute)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(isOn ? Color.paperDeep : .clear, in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("show \(name)")
    }

    private var answers: some View {
        VStack(alignment: .leading, spacing: 10) {
            Color.paperEdge.frame(height: 1)
            Text("Answered since you opened the app").font(.heading).accessibilityAddTraits(.isHeader)
            ForEach(answered) { item in
                Button { open(item.id, nil) } label: { ProposalRow(proposal: item.proposal, outcome: item.outcome).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
    }
}

/// A round face with a couple of lines under it.
struct FaceColumn<Words: View>: View {
    var face: Proposal.Face?
    @ViewBuilder var words: Words

    var body: some View {
        VStack(spacing: 1) {
            FaceImage(face: face ?? .init(photo: "", box: .zero)).frame(width: 94, height: 94).padding(.bottom, 6)
            words
        }
        .multilineTextAlignment(.center)
        .frame(minWidth: 104)
    }
}

private struct PhoneCard: View {
    var proposal: Proposal
    /// Across the whole page, or beside another one.
    var isBig: Bool
    var zoom: Namespace.ID
    var open: (String) -> Void

    var body: some View {
        Button { open(proposal.id) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Collage(lead: 2.1, isUpright: !isBig, gap: 3) {
                    ForEach(proposal.sure.spread(3), id: \.self) { AssetImage(id: $0, points: $0 == proposal.sure.spread(3).first ? 260 : 130) }
                }
                .frame(height: isBig ? 232 : 184)
                .clipShape(.rect(cornerRadius: 10))
                .matchedTransitionSource(id: proposal.id, in: zoom)
                VStack(alignment: .leading, spacing: 0) {
                    if isBig {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 12) { title.lineLimit(1); Spacer(minLength: 0); count }
                            title
                        }
                        ViewThatFits(in: .horizontal) { kind; kind }
                    } else {
                        title
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) { kind; Spacer(minLength: 0); count }
                            VStack(alignment: .leading, spacing: 0) { kind; count }
                        }
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("proposal")
    }

    private var title: some View {
        Text(proposal.shownTitle).font(isBig ? .heading : .custom("Fraunces", size: 18, relativeTo: .headline).weight(.medium)).multilineTextAlignment(.leading)
    }
    private var kind: some View { Text(proposal.kindName).font(.hand).foregroundStyle(proposal.tone) }
    private var count: some View { Text(proposal.photoCount).font(.count).foregroundStyle(Color.inkMute) }
}
#endif
