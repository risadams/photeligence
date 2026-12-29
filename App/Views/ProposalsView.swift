import Albums
import SwiftUI

extension Proposal {
    var tone: Color {
        switch kind {
        case .trip: .sepia
        case .place: .teal
        case .holiday: .plum
        case .person: .moss
        case .activity: .ochre
        }
    }

    var kindName: String { addsTo == nil ? kind.rawValue : "more for an album" }
    var shownTitle: String { title.isEmpty ? "Who's this?" : title }
}

struct ProposalsView: View {
    enum Screen: Hashable { case proposal(String), reading, people, about }

    @Environment(LibraryModel.self) private var library
    @State private var screen: Screen?

    private var settled: [LibraryModel.Settled] {
        library.settled.filter { item in !library.proposals.contains { $0.id == item.id } }
    }

    var body: some View {
        #if os(macOS)
        SheetSplit { list } detail: { opened }
        #else
        NavigationSplitView {
            list.navigationSplitViewColumnWidth(min: 320, ideal: 380, max: 460)
        } detail: {
            opened
        }
        #endif
    }

    private var list: some View {
        List(selection: $screen) {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Proposals").font(.display).accessibilityAddTraits(.isHeader)
                    Text("Nothing goes into Photos until you say so.").font(.small).foregroundStyle(Color.inkMute)
                }
                .selectionDisabled()
                row(.reading) { ReadingRow() }.accessibilityIdentifier("reading")
                ForEach(library.proposals) { proposal in
                    row(.proposal(proposal.id)) { ProposalRow(proposal: proposal) }.accessibilityIdentifier("proposal")
                }
                if library.proposals.isEmpty { empty.selectionDisabled() }
                ForEach(settled) { item in
                    row(.proposal(item.id)) { ProposalRow(proposal: item.proposal, outcome: item.outcome) }
                }
                row(.people) { PeopleRow() }.accessibilityIdentifier("people")
                row(.about) { Text("About and credits").font(.small).foregroundStyle(Color.inkMute) }
            }
            .listRowSeparator(.hidden)
            #if os(iOS)
            .listRowBackground(Color.clear)
            #else
            .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
            #endif
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.paper)
    }

    @ViewBuilder private func row<Label: View>(_ screen: Screen, @ViewBuilder label: () -> Label) -> some View {
        #if os(macOS)
        label().frame(maxWidth: .infinity, alignment: .leading).tag(screen)
            .listRowBackground(self.screen == screen ? Color.paperDeep : Color.clear)
        #else
        NavigationLink(value: screen, label: label)
        #endif
    }

    private var opened: some View {
        Group {
            switch screen {
            case .proposal(let id): detail(id)
            case .reading: ReadingView()
            case .people: PeopleView()
            case .about: AboutView()
            case nil: Text("Pick a proposal to see what's in it.").foregroundStyle(Color.inkMute)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.paper)
    }

    @ViewBuilder private func detail(_ id: String) -> some View {
        if let proposal = library.proposals.first(where: { $0.id == id }) {
            ProposalDetail(proposal: proposal).id(id)
        } else if let item = library.outcome(of: id) {
            SettledDetail(item: item)
        } else {
            Text("This proposal has changed. Pick it again from the list.").foregroundStyle(Color.inkMute).padding()
        }
    }

    @ViewBuilder private var empty: some View {
        if !library.hasLooked {
            HStack(spacing: 10) { ProgressView(); Text("Looking through your library") }.foregroundStyle(Color.inkMute)
        } else {
            Text(library.isReading
                ? "No trips or places to suggest yet. Holidays and activities turn up as I read."
                : "Nothing to suggest right now. New trips, places, holidays and activities will show up here.")
                .foregroundStyle(Color.inkMute)
        }
    }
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
        case nil: "\(proposal.sure.count) \(proposal.addsTo == nil ? "" : "new ")photo\(proposal.sure.count == 1 ? "" : "s")"
        }
    }
}
