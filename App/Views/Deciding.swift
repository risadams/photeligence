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
        case .created(let count) where proposal.kind == .extras: "\(count.formatted()) extra\(count == 1 ? " is" : "s are") in an album called \(proposal.title). \(Self.howToDelete)"
        case .added(let count) where proposal.kind == .extras: "\(count.formatted()) more \(count == 1 ? "is" : "are") in the album called \(proposal.title). \(Self.howToDelete)"
        case .created(let count): "Album created with \(count) photo\(count == 1 ? "" : "s"). If you use iCloud Photos, it will reach your other devices too."
        case .added(let count): "Added \(count) photo\(count == 1 ? "" : "s") to the album."
        case .dismissed where proposal.kind == .person && proposal.addsTo == nil: "Skipped. Photos wasn't touched. I'll ask again if they turn up in more photos."
        case .dismissed where proposal.kind == .described && proposal.addsTo == nil: "Stopped. Photos wasn't touched, and I'm not looking for these any more."
        case .dismissed: "Dismissed. Photos wasn't touched, and I won't suggest this one again."
        case .forgotten(let onOthers): "They won't be grouped. What I'd measured about this face is deleted here" + (onOthers ? ", and your other devices delete theirs when they next connect." : ".")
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

extension Draft {
    /// What tapping a photo does, or did.
    var hint: String { Self.hint(leftOut.count) }

    /// What it says when that many are left out.
    static func hint(_ count: Int) -> String {
        #if os(macOS)
        let tap = "Click", hold = "right-click"
        #else
        let tap = "Tap", hold = "hold"
        #endif
        return switch count {
        case 0: "\(tap) a photo to leave it out, or \(hold) it to see its tags."
        case 1: "1 photo left out. \(tap) it to put it back."
        default: "\(count) photos left out. \(tap) one to put it back."
        }
    }
}

/// Why these photos belong together. What a tap does gets a line of its own, because the photos below would
/// jump whenever the two of them wrapped differently.
struct Reason: View {
    var proposal: Proposal
    var draft: Draft

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(proposal.reason)
            // Always as tall as the longest thing it can say, for the same reason.
            ZStack(alignment: .topLeading) {
                ForEach([0, 1, max(2, proposal.sure.count)], id: \.self) { Text(Draft.hint($0)).hidden() }
                Text(draft.hint)
            }
        }
        .foregroundStyle(Color.inkSoft)
    }
}

/// A photo in a proposal. A tap leaves it out, and another puts it back.
struct PhotoTile: View {
    var id: String
    var points: CGFloat
    /// All of the proposal's, for stepping through them one by one.
    var line: [String]
    @Binding var draft: Draft
    @Environment(LibraryModel.self) private var library

    var body: some View {
        let isOut = draft.leftOut.contains(id)
        Button { draft.leftOut.formSymmetricDifference([id]) } label: {
            AssetImage(id: id, points: points)
                .opacity(isOut ? 0.28 : 1)
                .overlay { if isOut { Text("left out").font(.hand) } }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .looksCloser(id, among: line)
        .accessibilityLabel(library.taken[id].map { "Photo from \($0.formatted(date: .long, time: .shortened))" } ?? "Photo")
        .accessibilityValue(isOut ? "Left out" : "In the album")
        .accessibilityIdentifier("photo")
    }
}

/// Photos that might belong, each with the reason for the doubt.
struct Doubts: View {
    var proposal: Proposal
    @Binding var draft: Draft

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) { title; Spacer(minLength: 12); all }
                VStack(alignment: .leading, spacing: 6) { title; all }
            }
            ForEach(proposal.unsure) { doubt in
                HStack(spacing: 12) {
                    AssetImage(id: doubt.id, points: 84).frame(width: 84, height: 63).clipShape(.rect(cornerRadius: 6)).contentShape(.rect).looksCloser(doubt.id, among: proposal.unsure.map(\.id))
                    Text(doubt.reason).font(.small).foregroundStyle(Color.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
                    Button(draft.addedIn.contains(doubt.id) ? "Take out" : "Add") { draft.addedIn.formSymmetricDifference([doubt.id]) }.buttonStyle(.quiet)
                }
            }
        }
    }

    private var title: some View {
        Text("I'm not sure about \(proposal.unsure.count)").font(.heading).accessibilityAddTraits(.isHeader)
    }

    /// For when there are more than anyone wants to tap one by one.
    @ViewBuilder private var all: some View {
        let ids = Set(proposal.unsure.map(\.id))
        if ids.count > 3 {
            let areIn = ids.isSubset(of: draft.addedIn)
            Button(areIn ? "Take all out" : "Add all") { if areIn { draft.addedIn.subtract(ids) } else { draft.addedIn.formUnion(ids) } }
                .buttonStyle(.quiet).accessibilityIdentifier("all doubts")
        }
    }
}

struct UndoButton: View {
    var item: LibraryModel.Settled
    /// Where there's no room to say what it undoes.
    var isShort = false
    var done: () -> Void = {}
    @Environment(LibraryModel.self) private var library
    @State private var isWorking = false

    var body: some View {
        if !item.isForgotten {
            Button(isShort ? "Undo" : item.undoLabel) {
                isWorking = true
                Task {
                    await library.undo(item)
                    isWorking = false
                    done()
                }
            }
            .buttonStyle(.quiet)
            .disabled(isWorking)
            .accessibilityLabel(item.undoLabel)
            .accessibilityIdentifier("undo")
        }
    }
}

/// Deletes a face for good, so it asks first.
struct ForgetButton: View {
    var person: Proposal
    /// Quieter, for a page with a lot of people on it.
    var isAside = false
    @Environment(LibraryModel.self) private var library
    @State private var isAsking = false

    var body: some View {
        Button { isAsking = true } label: {
            if isAside { Text("Don't group them").font(.small).foregroundStyle(Color.inkMute).frame(minHeight: 44).contentShape(.rect) } else {
                Text("Don't group this person").font(.small.italic()).foregroundStyle(Color.rose).frame(minHeight: 44).contentShape(.rect)
            }
        }
            .buttonStyle(.plain).accessibilityIdentifier("forget")
            .confirmationDialog("Don't group this person?", isPresented: $isAsking) {
                Button("Delete their face data", role: .destructive) { Task { await library.forget(person) } }
            } message: {
                Text("This deletes what I've measured about this face, \(library.sharing.reachesOthers ? "here and on the devices that share with this one" : "on this device only, because it isn't sharing with your others"). That can't be undone. With nothing left to recognize them by, I may ask again if they turn up in \(People.fewestPhotos) new photos.")
            }
    }
}

extension Chapter {
    var name: String {
        switch length {
        case .day: start.formatted(.dateTime.weekday(.wide).month(.wide).day())
        case .month: start.formatted(.dateTime.month(.wide).year())
        case .year: start.formatted(.dateTime.year())
        }
    }
}

extension View {
    /// A field for a name: capitals, and nothing that "corrects" it.
    func naming(isPerson: Bool = true) -> some View {
        #if os(iOS)
        autocorrectionDisabled().textInputAutocapitalization(.words).textContentType(isPerson ? .name : nil).submitLabel(.done)
        #else
        self
        #endif
    }
}
