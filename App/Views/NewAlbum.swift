import Albums
import SwiftUI

/// Asks for the page where an album is described, from wherever in the window that's wanted. One per window.
@MainActor @Observable
final class Describer {
    struct Request: Equatable {
        /// The one to change. Nil for a new one.
        var wish: Wish?
        var id = UUID()
    }
    private(set) var request: Request?

    func callAsFunction(_ wish: Wish? = nil) { request = Request(wish: wish) }
}

/// Where an album is described. What was understood, and the photos that fit, turn up while it's being typed.
struct NewAlbum: View {
    /// The one being changed. Nil for a new one.
    var wish: Wish?
    var isSheet = false
    /// Called with the proposal, or with nil when nothing fits yet.
    var done: (String?) -> Void
    var cancel: () -> Void

    private struct Question: Equatable {
        var words: String
        var removed: Set<Wish.Rule>
        var isEither: Bool
        /// Goes up when more has been read.
        var round: Int
    }

    @Environment(LibraryModel.self) private var library
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.verticalSizeClass) private var height
    @State private var desk: WishDesk?
    @State private var question: Question
    @State private var answer = WishDesk.Answer()
    @State private var examples: [WishDesk.Example] = []
    @State private var cursor: TextSelection?
    @State private var isSaving = false
    @FocusState private var isWriting: Bool

    init(wish: Wish?, isSheet: Bool = false, done: @escaping (String?) -> Void, cancel: @escaping () -> Void) {
        self.wish = wish
        self.isSheet = isSheet
        self.done = done
        self.cancel = cancel
        _question = State(initialValue: Question(words: wish?.words ?? "", removed: [], isEither: wish?.isEither ?? false, round: 0))
    }

    var body: some View {
        Group {
            if isSheet {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) { words; if hasWords { photos(smallest: 78, most: 12) } else { exampleRows } }
                        .padding(EdgeInsets(top: 14, leading: 20, bottom: 24, trailing: 20))
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) { if canSave { decision.padding(EdgeInsets(top: 10, leading: 20, bottom: 8, trailing: 20)).background(Color.paper.ignoresSafeArea()) } }
            } else {
                GeometryReader { space in
                    let width = space.size.width - 80
                    if width >= 780 {
                        HStack(alignment: .top, spacing: 48) {
                            ScrollView { VStack(alignment: .leading, spacing: 28) { words; decision }.padding(EdgeInsets(top: 0, leading: 40, bottom: 40, trailing: 0)) }.frame(width: 420)
                            ScrollView { Group { if hasWords { photos(smallest: 132, most: 60) } else { exampleCards } }.padding(EdgeInsets(top: 8, leading: 0, bottom: 40, trailing: 40)) }
                        }
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 28) { words; decision; if hasWords { photos(smallest: 120, most: 24) } else { exampleCards } }
                                .padding(EdgeInsets(top: 0, leading: 40, bottom: 40, trailing: 40))
                        }
                    }
                }
            }
        }
        .background(Color.paper)
        .task { await open() }
        .task(id: question) { await ask() }
    }

    // MARK: Words

    private var words: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(wish == nil ? "New album" : "Change the words").font(isSheet ? .title : .display).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if isSheet {
                        Button("Close", systemImage: "xmark", action: cancel)
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Color.inkMute).frame(width: 44, height: 44).contentShape(.rect)
                            .accessibilityIdentifier("close").padding(.trailing, -12)
                    }
                }
                // With the biggest text, or a phone on its side, this would leave no room for anything else above the keyboard.
                if !isSheet || (height == .regular && !textSize.isAccessibilitySize) { Text("Who, where, when, or what's in the picture. Say it however you like.").foregroundStyle(Color.inkSoft) }
                TextField("What belongs in it?", text: $question.words, selection: $cursor, prompt: Text("beach days with the dog").foregroundStyle(Color.inkMute), axis: .vertical)
                    .font(.title).textFieldStyle(.plain).labelsHidden().focused($isWriting).padding(.vertical, 8)
                    .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
                    .submitLabel(.done).onSubmit(save)
                    .accessibilityIdentifier("words")
            }
            if hasWords {
                if !answer.rules.isEmpty { understood }
                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) { ForEach(notes, id: \.self) { Text($0) } }.foregroundStyle(Color.inkSoft).accessibilityElement(children: .combine).accessibilityIdentifier("notes")
                }
            }
        }
        // A phone's keyboard has no other way to say "done" in a field that can grow.
        .onChange(of: question.words) { _, new in
            guard new.contains(where: \.isNewline) else { return }
            // It may point past the end of what's left.
            cursor = nil
            question.words = new.split(whereSeparator: \.isNewline).joined(separator: " ")
            isWriting = false
        }
    }

    private var hasWords: Bool { !question.words.allSatisfy(\.isWhitespace) }

    private var exampleRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !examples.isEmpty { Text("Or try").font(.small).foregroundStyle(Color.inkMute) }
            ForEach(examples) { example in
                Button { use(example) } label: {
                    HStack(spacing: 14) {
                        AssetImage(id: example.photos.spread(3).first ?? "", points: 60).frame(width: 60, height: 46).clipShape(.rect(cornerRadius: 6))
                        Text(example.words).font(.small.italic()).foregroundStyle(Color.rose)
                        Spacer(minLength: 0)
                        Text(example.photos.count.formatted()).font(.count).foregroundStyle(Color.inkMute)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("example")
            }
        }
    }

    private var exampleCards: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !examples.isEmpty { Text("Or try one of these").font(.heading).accessibilityAddTraits(.isHeader) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 420), spacing: 24)], alignment: .leading, spacing: 24) {
                ForEach(examples) { example in
                    Button { use(example) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Collage { ForEach(example.photos.spread(3), id: \.self) { AssetImage(id: $0, points: 240) } }.frame(height: 160).clipShape(.rect(cornerRadius: 10))
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(example.words).font(.text.italic()).foregroundStyle(Color.rose).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Text(example.photos.count.formatted()).font(.count).foregroundStyle(Color.inkMute)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("example")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func use(_ example: WishDesk.Example) {
        cursor = nil
        question.words = example.words
        // So the photos can be seen.
        isWriting = false
    }

    private var understood: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What I understood").font(.heading).accessibilityAddTraits(.isHeader)
            Flow(spacing: 8) { ForEach(answer.rules) { chip($0) } }
            if answer.subjects.count > 1 {
                let names = answer.subjects.map(\.label)
                Flow(spacing: 2) {
                    choice(names.formatted(.list(type: .and).locale(Locale(identifier: "en_US"))), isEither: false)
                    choice(names.formatted(.list(type: .or).locale(Locale(identifier: "en_US"))), isEither: true)
                }
                .padding(.leading, -12)
            }
            if !answer.removed.isEmpty { Button("Put back what I took off") { question.removed = [] }.buttonStyle(.quiet).accessibilityIdentifier("put back") }
        }
    }

    private func chip(_ rule: Wish.Rule) -> some View {
        let count = answer.found.counts[rule] ?? 0
        return HStack(spacing: 8) {
            Circle().fill(rule.tone).frame(width: 9, height: 9)
            Text(rule.label).font(.small)
            Text(count.formatted()).font(.count).foregroundStyle(Color.inkMute)
            Button("Take off", systemImage: "xmark") { question.removed.insert(rule) }
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.rose)
                .frame(width: 32, height: 44).contentShape(.rect)
                .accessibilityLabel("Take off \(rule.label)").accessibilityIdentifier("take off")
        }
        .padding(.leading, 14)
        .padding(.vertical, -3)
        .background(Color.paperWarm, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.paperEdge, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(rule.label), fits \(count.formatted()) photo\(count == 1 ? "" : "s")")
        .accessibilityIdentifier("rule")
    }

    private func choice(_ name: String, isEither: Bool) -> some View {
        let isOn = question.isEither == isEither
        return Button { question.isEither = isEither } label: {
            Text(name).font(isOn ? .small.weight(.medium) : .small).foregroundStyle(isOn ? Color.ink : .inkSoft).multilineTextAlignment(.leading)
                .padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 36)
                .background(isOn ? Color.paperDeep : .clear, in: .rect(cornerRadius: 18))
                .frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(isEither ? "any" : "all")
    }

    /// Whatever couldn't be used, and why.
    private var notes: [String] {
        func quoted(_ words: [String], _ type: ListFormatStyle<StringStyle, [String]>.ListType) -> String {
            words.map { "“\($0)”" }.formatted(.list(type: type).locale(Locale(identifier: "en_US")))
        }
        var notes: [String] = []
        if !answer.unused.isEmpty { notes.append("I left out \(quoted(answer.unused, .and)). I can't judge \(answer.unused.count == 1 ? "that" : "those") from a photo.") }
        for name in answer.unknown {
            notes.append(WishDesk.isSelf(name)
                ? "I don't know which face is yours. Name yourself under People, then use that name here."
                : WishReading.isRelation(name)
                ? "I can't tell who “\(name)” is. Use the name you gave them under People."
                : name.contains(" ")
                ? "I don't know “\(name)”. If that's a person, name them under People first. If it's a place, try the nearest town."
                : "I don't know \(name) yet. Name them under People first. If \(name) is a pet, say what kind, like “our dog”.")
        }
        for name in answer.shared { notes.append("You know more than one \(name). Use the whole name.") }
        if answer.rules.isEmpty, answer.removed.isEmpty, answer.unused.isEmpty, hasWords, desk != nil { notes.append("There's nothing in that I can look for yet.") }
        return notes
    }

    // MARK: Photos

    @ViewBuilder private func photos(smallest: CGFloat, most: Int) -> some View {
        if !answer.rules.isEmpty {
            let ids = answer.found.sure
            VStack(alignment: .leading, spacing: 10) {
                Text(ids.isEmpty ? "Nothing fits yet" : ids.count == 1 ? "1 photo fits" : "\(ids.count.formatted()) photos fit").font(.heading)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier("fits")
                if let more { Text(more).font(.small).foregroundStyle(Color.inkSoft) }
                if !ids.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: smallest, maximum: smallest * 1.7), spacing: 4)], spacing: 4) {
                        // Newest first. The whole album is a tap away.
                        ForEach(ids.suffix(most).reversed(), id: \.self) { AssetImage(id: $0, points: smallest * 1.5).aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: 4)) }
                    }
                    .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var more: String? {
        if answer.found.isVague { return "I can tell someone's in these, but not who." }
        if answer.needsReading, library.done < library.total {
            return "I've read \(library.done.formatted()) of \(library.total.formatted()) photos, so more may turn up."
        }
        return answer.found.sure.isEmpty ? "I can keep looking as you take more." : nil
    }

    // MARK: Saving

    private var canSave: Bool { hasWords && !answer.rules.isEmpty }

    private var decision: some View {
        VStack(alignment: isSheet ? .center : .leading, spacing: 2) {
            if canSave {
                Button(saveLabel, action: save).buttonStyle(PrimaryButton(isWide: isSheet)).disabled(isSaving).accessibilityIdentifier("save")
            }
            if !isSheet, wish != nil { Button("Never mind", action: cancel).buttonStyle(.quiet).accessibilityIdentifier("cancel") }
        }
    }

    /// With the count, because a phone's keyboard covers the photos.
    private var saveLabel: String {
        switch answer.found.sure.count {
        case 0: "Keep looking"
        case 1: "See the photo"
        case let count: "See the \(count.formatted()) photos"
        }
    }

    private func save() {
        guard !isSaving, let desk else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            // The last few letters may not have been looked at yet.
            let (question, wish) = (question, wish)
            let latest = await Task.detached { desk.answer(question.words, without: question.removed, isEither: question.isEither) }.value
            answer = latest
            guard !latest.rules.isEmpty else { return }
            let isEither = question.isEither && latest.subjects.count > 1
            let words = question.words.trimmingCharacters(in: .whitespacesAndNewlines)
            var new = Wish(words: words, rules: latest.rules, isEither: isEither)
            if let wish { new.id = wish.id }
            done(await library.lookFor(new))
        }
    }

    // MARK: Working it out

    private func open() async {
        isWriting = true
        // A Mac selects everything when the cursor arrives, and then one stray key would replace it.
        if wish != nil {
            try? await Task.sleep(for: .milliseconds(50))
            cursor = TextSelection(insertionPoint: question.words.endIndex)
        }
        let first = await library.desk()
        if let wish { question.removed = Set(first.answer(wish.words).rules).subtracting(wish.rules) }
        desk = first
        question.round += 1
        examples = await Task.detached { first.examples() }.value
        // Reading carries on while this is open.
        while !Task.isCancelled {
            let read = library.done
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            if library.done != read {
                desk = await library.desk()
                question.round += 1
            }
        }
    }

    private func ask() async {
        guard let desk else { return }
        // Not for every letter.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        let question = question
        let new = await Task.detached(priority: .userInitiated) { desk.answer(question.words, without: question.removed, isEither: question.isEither) }.value
        if !Task.isCancelled { answer = new }
    }
}

extension WishDesk {
    static func isSelf(_ name: String) -> Bool { ["me", "myself", "i"].contains(name.lowercased()) }
}

extension Wish.Rule {
    var tone: Color {
        switch self {
        case .person: .moss
        case .place: .teal
        case .time: .plum
        case .shows: .ochre
        case .without: .inkMute
        }
    }
}

/// What was described but hasn't turned up yet.
struct StillLooking: View {
    @Environment(LibraryModel.self) private var library
    @Environment(Describer.self) private var describe
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Still looking").font(.heading).accessibilityAddTraits(.isHeader)
            ForEach(library.stillLooking) { wish in
                Group {
                    if textSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 0) { name(wish); HStack(spacing: 24) { buttons(wish) } }
                    } else {
                        HStack(spacing: 18) { name(wish); Spacer(minLength: 0); buttons(wish) }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("looking")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func name(_ wish: Wish) -> some View { Text(wish.title).foregroundStyle(Color.inkSoft) }

    @ViewBuilder private func buttons(_ wish: Wish) -> some View {
        Button("Change") { describe(wish) }.buttonStyle(.quiet).accessibilityLabel("Change the words of \(wish.title)").accessibilityIdentifier("change words")
        Button("Stop") { Task { await library.stopLooking(for: wish) } }.buttonStyle(.quiet).accessibilityLabel("Stop looking for \(wish.title)").accessibilityIdentifier("stop looking")
    }
}

/// Under a described proposal that hasn't been answered.
struct ChangeWords: View {
    var proposal: Proposal
    @Environment(LibraryModel.self) private var library
    @Environment(Describer.self) private var describe

    var body: some View {
        if proposal.kind == .described, proposal.addsTo == nil, let wish = library.wishes.first(where: { $0.id == proposal.id }) {
            Button("Change the words") { describe(wish) }.buttonStyle(.quiet).accessibilityIdentifier("change words")
        }
    }
}

/// One after another, and on to the next line when there's no more room.
struct Flow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let spots = spots(subviews, in: proposal.width ?? .infinity)
        return CGSize(width: spots.map(\.maxX).max() ?? 0, height: spots.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, spot) in zip(subviews, spots(subviews, in: bounds.width)) { view.place(at: CGPoint(x: bounds.minX + spot.minX, y: bounds.minY + spot.minY), proposal: .init(spot.size)) }
    }

    private func spots(_ subviews: Subviews, in width: CGFloat) -> [CGRect] {
        var next = CGPoint.zero, tallest: CGFloat = 0
        return subviews.map { view in
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(.init(width: width, height: nil)) }
            if next.x > 0, next.x + size.width > width {
                next = CGPoint(x: 0, y: next.y + tallest + spacing)
                tallest = 0
            }
            defer { next.x += size.width + spacing; tallest = max(tallest, size.height) }
            return CGRect(origin: next, size: size)
        }
    }
}
