#if os(iOS)
import Albums
import Faces
import SwiftUI

/// Asks who people are, one after another, without putting the keyboard away.
struct NamingSheet: View {
    /// Everyone waiting when it opened, in the order they're asked about.
    var line: [String]
    @Environment(LibraryModel.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("\(index + 1) of \(line.count)").font(.count).foregroundStyle(Color.inkMute)
                        Spacer()
                        Button("Close", systemImage: "xmark") { dismiss() }
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Color.inkMute).frame(width: 44, height: 44).contentShape(.rect)
                            .accessibilityIdentifier("close").padding(.trailing, -12)
                    }
                    .frame(minHeight: 50)
                    if let person { WhoIsThis(person: person).id(person.id) }
                    if let last { news(last).padding(.top, 8) }
                }
                .padding(EdgeInsets(top: 10, leading: 20, bottom: 20, trailing: 20))
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.paper)
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        // Named, skipped, forgotten, or answered on another device: on to the next, or done.
        .onChange(of: person?.id) { if person == nil { moveOn() } }
    }

    private var person: Proposal? { library.strangers.first { $0.id == line[index] } }

    /// The one answered just now, while there's still someone to ask about.
    private var last: LibraryModel.Settled? { library.dealtWith.last { line.contains($0.id) } }

    private func moveOn() {
        let order = Array(line.indices[(index + 1)...]) + Array(line.indices[..<index])
        if let next = order.first(where: { place in library.strangers.contains { $0.id == line[place] } }) { index = next } else { dismiss() }
    }

    private func news(_ item: LibraryModel.Settled) -> some View {
        HStack(spacing: 14) {
            Text(item.wentIn ? "\(item.proposal.shownTitle) is in Photos." : item.outcome == .forgotten ? "Their face data is deleted." : "Skipped.")
                .font(.small).foregroundStyle(Color.inkSoft).accessibilityIdentifier("outcome")
            UndoButton(item: item, isShort: true) { if let place = line.firstIndex(of: item.id) { index = place } }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct WhoIsThis: View {
    var person: Proposal
    @Environment(LibraryModel.self) private var library
    @State private var draft: Draft
    @State private var isWorking = false
    @FocusState private var isNaming: Bool

    init(person: Proposal) {
        self.person = person
        _draft = State(initialValue: Draft(person))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 3) {
                FaceImage(face: person.face ?? .init(photo: "", box: .zero), isRound: false).frame(width: 168)
                let some = person.sure.spread(4)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 2), spacing: 3) {
                    ForEach(some, id: \.self) { AssetImage(id: $0, points: 100).frame(height: 82.5) }
                }
            }
            .frame(height: 168)
            .clipShape(.rect(cornerRadius: 10))
            HStack {
                Text("in \(person.sure.count.formatted()) photos").font(.count).foregroundStyle(Color.inkMute)
                Spacer()
                NavigationLink("See the photos") { PersonPhotos(person: person, draft: $draft) }.buttonStyle(.quiet).accessibilityIdentifier("see photos")
            }
            TextField("Who's this?", text: $draft.title, prompt: Text("Who's this?").foregroundStyle(Color.inkMute))
                .font(.title).textFieldStyle(.plain).frame(minHeight: 48)
                .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
                .naming().focused($isNaming).onSubmit(approve)
                .accessibilityIdentifier("title")
            if let same = library.sameAlbum(for: person, draft) {
                Text("You already have an album called \(same.title). These photos will go in it. If this is someone else, use a different name.")
                    .font(.small).foregroundStyle(Color.inkSoft).padding(.top, 10).accessibilityIdentifier("same name")
            }
            VStack(spacing: 2) {
                if !name.isEmpty {
                    Button(library.approveLabel(for: person, draft), action: approve).buttonStyle(.primaryWide)
                        .disabled(draft.chosen(from: person).isEmpty).accessibilityIdentifier("approve")
                } else if let guess = library.faces.guesses[person.id] {
                    Button("Is it \(guess), from your Contacts?") { draft.title = guess }.buttonStyle(.quiet).frame(minHeight: 54).accessibilityIdentifier("use guess")
                }
                Button("I don't know them") { act { await library.dismiss(person) } }.buttonStyle(.quiet).accessibilityIdentifier("dismiss")
            }
            .frame(maxWidth: .infinity)
            .disabled(isWorking)
            .padding(.top, 16)
        }
        .onAppear { isNaming = true }
    }

    private var name: String { draft.name(for: person) }

    private func approve() {
        guard !name.isEmpty, !draft.chosen(from: person).isEmpty else { return }
        act { await library.approve(person, title: name, ids: draft.chosen(from: person)) }
    }

    private func act(_ work: @escaping () async -> Void) {
        guard !isWorking else { return }
        isWorking = true
        Task {
            await work()
            isWorking = false
        }
    }
}

/// Every photo of someone, to check it's one person, and to leave some out.
private struct PersonPhotos: View {
    var person: Proposal
    @Binding var draft: Draft
    @Environment(LibraryModel.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                Reason(proposal: person, draft: draft).padding(.horizontal, 20)
                PhoneChapters(proposal: person, draft: $draft)
                if !person.unsure.isEmpty { Doubts(proposal: person, draft: $draft).padding(.horizontal, 20) }
                ForgetButton(person: person).padding(.horizontal, 20)
            }
            .padding(.bottom, 24)
        }
        .background(Color.paper)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        .tint(.rose)
        .onChange(of: library.strangers.contains { $0.id == person.id }) { _, isHere in if !isHere { dismiss() } }
    }
}
#endif
