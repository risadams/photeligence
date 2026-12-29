import Albums
import SwiftUI

extension Proposal.Kind {
    var tone: Color {
        switch self {
        case .trip: .sepia
        case .place: .teal
        case .holiday: .plum
        case .person: .moss
        case .activity: .ochre
        }
    }
}

extension Proposal {
    var tone: Color { kind.tone }
    var kindName: String { addsTo == nil ? kind.rawValue : "more for an album" }
    var shownTitle: String { title.isEmpty ? "Who's this?" : title }
}

#if os(iOS)
struct ProposalsView: View {
    enum Screen: Hashable { case proposal(String), reading, people, about }

    @Environment(LibraryModel.self) private var library
    @State private var screen: Screen?

    var body: some View {
        NavigationSplitView {
            List(selection: $screen) {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Proposals").font(.display).accessibilityAddTraits(.isHeader)
                        Text("Nothing goes into Photos until you say so.").font(.small).foregroundStyle(Color.inkMute)
                    }
                    .selectionDisabled()
                    NavigationLink(value: Screen.reading) { ReadingRow() }.accessibilityIdentifier("reading")
                    ForEach(library.proposals) { proposal in
                        NavigationLink(value: Screen.proposal(proposal.id)) { ProposalRow(proposal: proposal) }
                            .accessibilityIdentifier("proposal")
                    }
                    if library.proposals.isEmpty { NothingYet().selectionDisabled() }
                    ForEach(library.dealtWith) { item in
                        NavigationLink(value: Screen.proposal(item.id)) { ProposalRow(proposal: item.proposal, outcome: item.outcome) }
                    }
                    NavigationLink(value: Screen.people) { PeopleRow() }.accessibilityIdentifier("people")
                    NavigationLink(value: Screen.about) { Text("About and credits").font(.small).foregroundStyle(Color.inkMute) }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.paper)
            .navigationSplitViewColumnWidth(min: 320, ideal: 380, max: 460)
        } detail: {
            Group {
                switch screen {
                case .proposal(let id): OpenedProposal(id: id)
                case .reading: ReadingView()
                case .people: PeopleView()
                case .about: AboutView()
                case nil: Text("Pick a proposal to see what's in it.").foregroundStyle(Color.inkMute)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.paper)
        }
    }
}

/// A proposal, or what came of it.
struct OpenedProposal: View {
    var id: String
    @Environment(LibraryModel.self) private var library

    var body: some View {
        if let proposal = library.proposals.first(where: { $0.id == id }) {
            ProposalDetail(proposal: proposal).id(id)
        } else if let item = library.outcome(of: id) {
            SettledDetail(item: item)
        } else {
            Text("This proposal has changed. Pick it again from the list.").foregroundStyle(Color.inkMute).padding()
        }
    }
}
#endif

struct NothingYet: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        if !library.hasLooked {
            HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Looking through your library") }.foregroundStyle(Color.inkMute)
        } else {
            Text(library.isReading
                ? "No trips or places to suggest yet. Holidays and activities turn up as I read."
                : "Nothing to suggest right now. New trips, places, holidays and activities will show up here.")
                .foregroundStyle(Color.inkMute)
        }
    }
}

extension LibraryModel {
    /// Answered since the app opened, and not back as a proposal.
    var dealtWith: [Settled] { settled.filter { item in !proposals.contains { $0.id == item.id } } }
}

struct ProposalRow: View {
    var proposal: Proposal
    var outcome: LibraryModel.Outcome?

    var body: some View {
        HStack(spacing: 16) {
            Group {
                if let face = proposal.face {
                    FaceImage(face: face).frame(width: 80, height: 80).frame(width: 104)
                } else {
                    AssetImage(id: cover, points: 116).frame(width: 104, height: 80).clipShape(.rect(cornerRadius: 8))
                }
            }
            .opacity(outcome == nil ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 2) {
                Text(proposal.shownTitle).font(.heading)
                Text(proposal.kindName).font(.hand).foregroundStyle(proposal.tone)
                Text(note).font(.count).foregroundStyle(Color.inkMute)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private var cover: String { proposal.sure.isEmpty ? "" : proposal.sure[proposal.sure.count / 2] }

    private var note: String {
        switch outcome {
        case .created, .added: "in Photos"
        case .dismissed: "dismissed"
        case .forgotten: "face data deleted"
        case nil: proposal.photoCount
        }
    }
}
