import Albums
import SwiftUI

/// The app once it can see the photos. The Mac and iPad have room for a wall. An iPhone gets tabs.
struct ProposalsView: View {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        // A big iPhone on its side counts as wide too, but it's far too short for the wall.
        if width == .regular, UIDevice.current.userInterfaceIdiom == .pad { WideView() } else { PhoneTabs() }
    }
    #else
    var body: some View { WideView() }
    #endif
}

extension Proposal.Kind {
    var tone: Color {
        switch self {
        case .described: .ink
        case .trip: .sepia
        case .place: .teal
        case .holiday: .plum
        case .person: .moss
        case .activity: .ochre
        case .event: .indigo
        case .extras: .teal
        }
    }

    var plural: String {
        switch self {
        case .described: "You asked for"
        case .trip: "Trips"
        case .place: "Places"
        case .holiday: "Holidays"
        case .person: "People"
        case .activity: "Activities"
        case .event: "Events"
        case .extras: "Duplicates"
        }
    }
}

extension Proposal {
    var tone: Color { kind.tone }
    var kindName: String { addsTo != nil ? "more for an album" : isRule ? "your rule" : kind == .described ? "you asked for this" : kind.rawValue }
    var shownTitle: String { title.isEmpty ? "Who's this?" : title }
}

extension LibraryModel {
    /// People who don't have a name yet.
    var strangers: [Proposal] { proposals.filter(\.isStranger) }

    /// Answered since the app opened, and not back as a proposal.
    var dealtWith: [Settled] { settled.filter { item in !proposals.contains { $0.id == item.id } } }

    /// People given a name since the app opened.
    var justNamed: [Settled] { dealtWith.filter { $0.proposal.face != nil && $0.wentIn } }

    /// Above the faces that need a name. `most` is how many are shown.
    func facesTitle(most: Int) -> String {
        switch strangers.count {
        case 0: "Just named"
        case 1: "This person keeps turning up"
        case let count where count <= most: "These \(NumberFormatter.localizedString(from: count as NSNumber, number: .spellOut)) keep turning up"
        default: "These people keep turning up"
        }
    }
}

struct NothingYet: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        if !library.hasLooked {
            HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Looking through your library") }.foregroundStyle(Color.inkMute)
        } else {
            Text(library.isReading
                ? "No trips or places to suggest yet. Holidays and activities turn up as I read."
                : "Nothing to suggest right now. New trips, places, holidays and activities will show up here. You can also describe an album yourself, or build a rule for one.")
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
                } else if proposal.sure.isEmpty {
                    // Asked for, and given up on before anything turned up.
                    Image(systemName: proposal.isRule ? "slider.horizontal.below.rectangle" : "pencil.line").font(.system(size: 20)).foregroundStyle(Color.inkMute).frame(width: 104, height: 80).background(Color.paperDeep, in: .rect(cornerRadius: 8))
                } else {
                    AssetImage(id: proposal.sure.spread(3).first ?? "", points: 116).frame(width: 104, height: 80).clipShape(.rect(cornerRadius: 8))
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

    private var note: String {
        switch outcome {
        case .created, .added: "in Photos"
        case .dismissed: proposal.kind == .described && proposal.addsTo == nil ? "stopped" : "dismissed"
        case .forgotten: "face data deleted"
        case nil: proposal.photoCount
        }
    }
}
