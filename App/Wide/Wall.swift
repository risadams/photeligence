import Albums
import SwiftUI

/// Every proposal at once. People can be named right here.
struct Wall: View {
    /// Nil for all of them.
    var kind: Proposal.Kind?
    var open: (String) -> Void
    var showPeople: () -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(Describer.self) private var describe
    @AppStorage("listHidden") private var isListHidden = false
    @State private var width: CGFloat = 0
    private let gap: CGFloat = 28
    /// More than this, and the faces would push the albums off the screen.
    private let mostFaces = 6

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack(alignment: .firstTextBaseline, spacing: 20) {
                    Text(kind?.plural ?? "Proposals").font(.display).accessibilityAddTraits(.isHeader)
                    Text("Nothing goes into Photos until you say so.").font(.small).foregroundStyle(Color.inkMute)
                    // The sidebar has this too, when it's there.
                    if isListHidden {
                        Spacer(minLength: 0)
                        Button("New album") { describe() }.buttonStyle(.quiet).accessibilityIdentifier("describe")
                    }
                }
                if kind == nil || kind == .described, !library.stillLooking.isEmpty { StillLooking().frame(maxWidth: 640) }
                if kind == nil, !(library.strangers.isEmpty && library.justNamed.isEmpty) { faces }
                if albums.isEmpty, kind != nil || library.strangers.isEmpty, kind != .described { NothingYet().frame(maxWidth: 520, alignment: .leading) }
                if width > 0, !albums.isEmpty { cards }
                if !answered.isEmpty { answers }
            }
            // The cards are as wide as the last measurement says. Without the zero, they'd hold the wall open at that width, and when
            // the sidebar came back there'd be no room for it.
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .padding(EdgeInsets(top: 0, leading: 40, bottom: 44, trailing: 40))
        }
    }

    private var albums: [Proposal] { library.proposals.filter { !$0.isStranger && (kind == nil || $0.kind == kind) } }
    private var answered: [LibraryModel.Settled] {
        library.dealtWith.filter { item in kind == nil ? !(item.proposal.face != nil && item.wentIn) : item.proposal.kind == kind }.reversed()
    }

    private var faces: some View {
        // Where two wouldn't fit side by side, names go under the faces, and three do.
        let isNarrow = width < 532
        let layout = isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(library.facesTitle(most: mostFaces)).font(.heading).accessibilityAddTraits(.isHeader)
                Spacer()
                if library.strangers.count > mostFaces { Button("See all \(library.strangers.count)", action: showPeople).buttonStyle(.quiet) }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: isNarrow ? 140 : 250, maximum: 420), spacing: isNarrow ? 24 : 32, alignment: .topLeading)], alignment: .leading, spacing: 20) {
                ForEach(library.strangers.prefix(mostFaces)) { person in
                    layout {
                        Button { open(person.id) } label: { FaceImage(face: person.face ?? .init(photo: "", box: .zero)).frame(width: 84, height: 84) }
                            .buttonStyle(.plain).help("See the photos").accessibilityLabel("See the photos")
                        NameField(person: person)
                    }
                }
                ForEach(library.justNamed) { item in layout { JustNamed(item: item) } }
            }
            if !(albums.isEmpty && answered.isEmpty) { Color.paperEdge.frame(height: 1).padding(.top, 14) }
        }
    }

    @ViewBuilder private var cards: some View {
        let columns = max(1, Int((width + gap) / (300 + gap)))
        let column = (width - gap * CGFloat(columns - 1)) / CGFloat(columns)
        // The first one gets twice the room, when there's a second column to take it from.
        let first = columns > 1 ? columns - 1 : 0
        VStack(alignment: .leading, spacing: 30) {
            if first > 0 {
                HStack(alignment: .top, spacing: gap) {
                    ForEach(Array(albums.prefix(first).enumerated()), id: \.element.id) { index, album in
                        ProposalCard(proposal: album, pictures: index == 0 ? 5 : 3, open: open).frame(width: index == 0 ? column * 2 + gap : column)
                    }
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(column), spacing: gap, alignment: .top), count: columns), alignment: .leading, spacing: 30) {
                ForEach(albums.dropFirst(first)) { ProposalCard(proposal: $0, pictures: 3, open: open) }
            }
        }
    }

    private var answers: some View {
        VStack(alignment: .leading, spacing: 16) {
            Color.paperEdge.frame(height: 1)
            Text("Answered since you opened the app").font(.heading).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 420), spacing: gap)], alignment: .leading, spacing: 8) {
                ForEach(answered) { item in
                    Button { open(item.id) } label: { ProposalRow(proposal: item.proposal, outcome: item.outcome).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}

struct ProposalCard: View {
    var proposal: Proposal
    var pictures: Int
    var open: (String) -> Void

    var body: some View {
        Button { open(proposal.id) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Collage {
                    ForEach(proposal.sure.spread(pictures), id: \.self) { AssetImage(id: $0, points: $0 == proposal.sure.spread(pictures).first ? 420 : 200) }
                }
                .frame(height: 208)
                .clipShape(.rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(proposal.shownTitle).font(.heading).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Text(proposal.photoCount).font(.count).foregroundStyle(Color.inkMute)
                    }
                    Text(proposal.kindName).font(.hand).foregroundStyle(proposal.tone)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("proposal")
    }
}

/// Asks who someone is. The button that makes their album turns up with the name, and says what it'll do.
struct NameField: View {
    var person: Proposal
    @Environment(LibraryModel.self) private var library
    @State private var draft: Draft
    @State private var isWorking = false
    #if os(macOS)
    static let height: CGFloat = 38
    #else
    static let height: CGFloat = 44
    #endif

    init(person: Proposal) {
        self.person = person
        _draft = State(initialValue: Draft(person))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("in \(person.sure.count.formatted()) photos").font(.count).foregroundStyle(Color.inkMute)
            TextField("Who's this?", text: $draft.title, prompt: Text("Who's this?").foregroundStyle(Color.inkMute))
                .textFieldStyle(.plain).font(.heading).frame(minHeight: Self.height)
                .naming()
                .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
                .onSubmit(approve)
                .accessibilityIdentifier("name")
            if !draft.name(for: person).isEmpty {
                Button(library.approveLabel(for: person, draft), action: approve).buttonStyle(.quiet).disabled(isWorking).accessibilityIdentifier("approve name")
            } else if let guess = library.faces.guesses[person.id] {
                Button("Is it \(guess)?") { draft.title = guess }.buttonStyle(.quiet).help("From your Contacts").accessibilityIdentifier("use guess")
            }
        }
    }

    private func approve() {
        guard !isWorking, !draft.name(for: person).isEmpty else { return }
        isWorking = true
        Task {
            await library.approve(person, title: draft.name(for: person), ids: draft.chosen(from: person))
            isWorking = false
        }
    }
}

/// Someone who was given a name a moment ago, with a way back. Laid out by whatever it's in.
struct JustNamed: View {
    var item: LibraryModel.Settled

    var body: some View {
        if let face = item.proposal.face { FaceImage(face: face).frame(width: 84, height: 84) }
        VStack(alignment: .leading, spacing: 2) {
            Text("in Photos").font(.count).foregroundStyle(Color.inkMute)
            Text(item.proposal.shownTitle).font(.heading).frame(minHeight: NameField.height)
            UndoButton(item: item)
        }
    }
}
