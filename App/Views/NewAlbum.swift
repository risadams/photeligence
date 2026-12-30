import Albums
import SwiftUI

/// Asks for the page where an album is described or built, from wherever in the window that's wanted. One per window.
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

/// Where an album is described, or built as a rule. What was understood, and the photos that fit, turn up as it changes.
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
        /// The rule being built. Nil while describing.
        var draft: RuleDraft?
        /// Goes up when more has been read.
        var round: Int

        func answer(from desk: WishDesk) -> WishDesk.Answer { draft.map(desk.answer) ?? desk.answer(words, without: removed, isEither: isEither) }
    }

    private struct Counting: Equatable {
        var isBuilding: Bool
        var round: Int
    }

    @Environment(LibraryModel.self) private var library
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.verticalSizeClass) private var height
    @State private var desk: WishDesk?
    @State private var question: Question
    @State private var answer = WishDesk.Answer()
    @State private var examples: [WishDesk.Example] = []
    @State private var choices: WishDesk.Choices?
    @State private var things: [WishFinder.Choice]?
    /// The rule that was left to go back to describing, and the words it goes with.
    @State private var left: (words: String, draft: RuleDraft)?
    /// "June or dogs" can't be said in a rule, where who and what are separate.
    @State private var wasMixed = false
    @State private var cursor: TextSelection?
    @State private var isSaving = false
    @FocusState private var isWriting: Bool

    init(wish: Wish?, isSheet: Bool = false, done: @escaping (String?) -> Void, cancel: @escaping () -> Void) {
        self.wish = wish
        self.isSheet = isSheet
        self.done = done
        self.cancel = cancel
        _question = State(initialValue: Question(words: wish?.words ?? "", removed: [], isEither: wish?.isEither ?? false, draft: wish.flatMap { $0.build == nil ? nil : RuleDraft($0) }, round: 0))
    }

    var body: some View {
        Group {
            if isSheet {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) { form; if hasAsked { photos(smallest: 78, most: 12) } else if question.draft == nil { exampleRows } }
                        .padding(EdgeInsets(top: 14, leading: 20, bottom: 24, trailing: 20))
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) { if canSave { decision.padding(EdgeInsets(top: 10, leading: 20, bottom: 8, trailing: 20)).background(Color.paper.ignoresSafeArea()) } }
            } else {
                GeometryReader { space in
                    let width = space.size.width - 80
                    // An iPad's keyboard would cover the button when it's on its side.
                    let isShort = space.size.height < 560
                    if width >= 780 {
                        HStack(alignment: .top, spacing: 48) {
                            ScrollView { VStack(alignment: .leading, spacing: 28) { form; if !isShort { decision } }.padding(EdgeInsets(top: 0, leading: 40, bottom: 40, trailing: 0)) }
                                .safeAreaInset(edge: .bottom, alignment: .leading, spacing: 0) { if isShort { decision.padding(EdgeInsets(top: 8, leading: 40, bottom: 8, trailing: 0)).frame(maxWidth: .infinity, alignment: .leading).background(Color.paper) } }
                                .frame(width: 420)
                            ScrollView { Group { if hasAsked { photos(smallest: 132, most: 60) } else { suggestions } }.padding(EdgeInsets(top: 8, leading: 0, bottom: 40, trailing: 40)) }
                        }
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 28) { form; decision; if hasAsked { photos(smallest: 120, most: 24) } else { suggestions } }
                                .padding(EdgeInsets(top: 0, leading: 40, bottom: 40, trailing: 40))
                        }
                    }
                }
            }
        }
        .background(Color.paper)
        .task { await open() }
        .task(id: question) { await ask() }
        .task(id: Counting(isBuilding: question.draft != nil, round: question.round)) {
            guard question.draft != nil, let desk else { return }
            let new = await Task.detached { desk.choices() }.value
            if !Task.isCancelled { choices = new }
            let some = await Task.detached { desk.things() }.value
            if !Task.isCancelled { things = some }
        }
    }

    // MARK: Asking

    private var form: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 20) { title; if canSwitch, !isCrowded { ways.fixedSize() }; Spacer(minLength: 0); close }
                    VStack(alignment: .leading, spacing: 0) { HStack { title; Spacer(minLength: 0); close }; if canSwitch, !isCrowded { ways.padding(.leading, -12) } }
                }
                if question.draft == nil { words }
                if canSwitch, isCrowded { ways.padding(.leading, -12) }
            }
            if album != nil { Text("What's already in the album stays. New photos that fit come back as a proposal.").foregroundStyle(Color.inkSoft).accessibilityIdentifier("stays") }
            if let draft = question.draft {
                RuleForm(draft: Binding { question.draft ?? draft } set: { question.draft = $0 }, answer: answer, choices: choices, things: things, desk: desk)
            } else if hasWords, !answer.rules.isEmpty {
                understood
            }
            if !notes.isEmpty {
                VStack(alignment: .leading, spacing: 8) { ForEach(notes, id: \.self) { Text($0) } }.foregroundStyle(Color.inkSoft).accessibilityElement(children: .combine).accessibilityIdentifier("notes")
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

    private var title: some View {
        Text(wish == nil ? "New album" : wish?.build != nil ? "Change the rule" : "Change the words").font(isSheet ? .title : .display).fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: false)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var close: some View {
        if isSheet {
            Button("Close", systemImage: "xmark", action: cancel)
                .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Color.inkMute).frame(width: 44, height: 44).contentShape(.rect)
                .accessibilityIdentifier("close").padding(.trailing, -12)
        }
    }

    /// A rule has no words to go back to.
    private var canSwitch: Bool { wish?.build == nil }

    /// On a phone with the biggest text, there's only room for the title and the words above the keyboard.
    private var isCrowded: Bool { isSheet && textSize.isAccessibilitySize && question.draft == nil }

    private var ways: some View {
        Flow(spacing: 2) {
            Pill(name: "Describe it", isOn: question.draft == nil, action: describe).accessibilityIdentifier("describe it")
            Pill(name: "Build a rule", isOn: question.draft != nil, action: build).accessibilityIdentifier("build a rule")
        }
    }

    private func describe() {
        guard let draft = question.draft else { return }
        left = (question.words, draft)
        question.draft = nil
        isWriting = true
    }

    /// Starts from what was understood, so describing first and adjusting after works too.
    private func build() {
        guard question.draft == nil else { return }
        isWriting = false
        if let left, left.words == question.words { question.draft = left.draft; return }
        let isEither = question.isEither && answer.subjects.count > 1
        question.draft = hasWords ? RuleDraft(rules: answer.rules, build: .init(anyPerson: isEither, anyThing: isEither)) : RuleDraft()
        wasMixed = isEither && question.draft?.people.isEmpty == false && question.draft?.things.isEmpty == false
    }

    @ViewBuilder private var words: some View {
        // With the biggest text, or a phone on its side, this would leave no room for anything else above the keyboard.
        if !isSheet || (height == .regular && !textSize.isAccessibilitySize) { Text("Who, where, when, or what's in the picture. Say it however you like.").foregroundStyle(Color.inkSoft) }
        TextField("What belongs in it?", text: $question.words, selection: $cursor, prompt: Text("beach days with the dog").foregroundStyle(Color.inkMute), axis: .vertical)
            .font(.title).textFieldStyle(.plain).labelsHidden().focused($isWriting).padding(.vertical, 8)
            .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
            .submitLabel(.done).onSubmit(save)
            .accessibilityIdentifier("words")
    }

    private var hasWords: Bool { !question.words.allSatisfy(\.isWhitespace) }
    private var hasAsked: Bool { question.draft?.isEnough ?? hasWords }

    @ViewBuilder private var suggestions: some View {
        if question.draft == nil { exampleCards } else {
            Text("The photos that fit show up here.").foregroundStyle(Color.inkMute).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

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
            Flow(spacing: 8) { ForEach(answer.rules) { rule in RuleChip(rule: rule, name: rule.label, count: answer.found.counts[rule] ?? 0) { question.removed.insert(rule) } } }
            if answer.subjects.count > 1 {
                let names = answer.subjects.map(\.label)
                Flow(spacing: 2) {
                    Pill(name: names.formatted(.list(type: .and).locale(Locale(identifier: "en_US"))), isOn: !question.isEither) { question.isEither = false }.accessibilityIdentifier("all")
                    Pill(name: names.formatted(.list(type: .or).locale(Locale(identifier: "en_US"))), isOn: question.isEither) { question.isEither = true }.accessibilityIdentifier("any")
                }
                .padding(.leading, -12)
            }
            if !answer.removed.isEmpty { Button("Put back what I took off") { question.removed = [] }.buttonStyle(.quiet).accessibilityIdentifier("put back") }
        }
    }

    /// Whatever couldn't be used, and why.
    private var notes: [String] {
        func quoted(_ words: [String], _ type: ListFormatStyle<StringStyle, [String]>.ListType) -> String {
            words.map { "“\($0)”" }.formatted(.list(type: type).locale(Locale(identifier: "en_US")))
        }
        if let draft = question.draft { return ruleNotes(draft) }
        guard hasWords else { return [] }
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
        if answer.rules.isEmpty, answer.removed.isEmpty, answer.unused.isEmpty, desk != nil { notes.append("There's nothing in that I can look for yet.") }
        return notes
    }

    private func ruleNotes(_ draft: RuleDraft) -> [String] {
        var notes: [String] = []
        if wasMixed, !draft.people.isEmpty, !draft.things.isEmpty { notes.append("A rule keeps who and what apart, so each photo needs someone and something from your lists.") }
        for name in answer.unknown { notes.append("I can't find any photos of \(name). Give someone that name under People, or take it off.") }
        let (places, people) = (draft.rules.compactMap { if case .outside(let name) = $0 { name } else { nil } }, draft.rules.contains { if case .withoutPerson = $0 { true } else { false } })
        if answer.found.unplaced > 0, !places.isEmpty {
            let isOne = answer.found.unplaced == 1
            notes.append("\(answer.found.unplaced.formatted()) more would fit, but \(isOne ? "has" : "have") no location saved, so \(isOne ? "it" : "they") might be from \(places.formatted(.list(type: .or).locale(Locale(identifier: "en_US")))). I've left \(isOne ? "it" : "them") out.")
        }
        if people, !library.faces.isOn {
            notes.append("Face matching is off, so I can't tell who's in newer photos. I've left those out.")
        } else if people, library.facesDone < library.total {
            notes.append("I've looked for faces in \(library.facesDone.formatted()) of \(library.total.formatted()) photos. The rest are left out until I have.")
        }
        if !draft.rules.isEmpty, !draft.isEnough { notes.append("Add who, where, when or what first. Leaving things out comes after that.") }
        return notes
    }

    // MARK: Photos

    @ViewBuilder private func photos(smallest: CGFloat, most: Int) -> some View {
        if canSave {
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

    private var canSave: Bool { hasAsked && !answer.rules.isEmpty }
    /// The album in Photos that this already led to.
    private var album: String? { wish.flatMap(library.album) }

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
        if album != nil { return "Save" }
        return switch answer.found.sure.count {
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
            let latest = await Task.detached { question.answer(from: desk) }.value
            answer = latest
            guard !latest.rules.isEmpty, question.draft?.isEnough ?? true else { return }
            let isEither = question.isEither && latest.subjects.count > 1
            let words = question.words.trimmingCharacters(in: .whitespacesAndNewlines)
            var new = question.draft?.wish ?? Wish(words: words, rules: latest.rules, isEither: isEither)
            if let wish { new.id = wish.id }
            let (hadAlbum, found) = (album != nil, await library.lookFor(new))
            // Nothing new for an album that's already there, so back to where they were.
            if hadAlbum, found == nil { cancel() } else { done(found) }
        }
    }

    // MARK: Working it out

    private func open() async {
        isWriting = question.draft == nil
        // A Mac selects everything when the cursor arrives, and then one stray key would replace it.
        if wish != nil, isWriting {
            try? await Task.sleep(for: .milliseconds(50))
            cursor = TextSelection(insertionPoint: question.words.endIndex)
        }
        let first = await library.desk()
        if let wish, wish.build == nil { question.removed = Set(first.answer(wish.words).rules).subtracting(wish.rules) }
        desk = first
        question.round += 1
        examples = await Task.detached { first.examples() }.value
        // Reading carries on while this is open.
        while !Task.isCancelled {
            let (read, looked) = (library.done, library.facesDone)
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            if library.done != read || library.facesDone != looked {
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
        let new = await Task.detached(priority: .userInitiated) { question.answer(from: desk) }.value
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
        case .without, .withoutPerson, .outside: .inkMute
        }
    }
}

/// What was asked for but hasn't turned up yet.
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
        Button("Change") { describe(wish) }.buttonStyle(.quiet).accessibilityLabel(wish.build == nil ? "Change the words of \(wish.title)" : "Change the rule for \(wish.title)").accessibilityIdentifier("change words")
        Button("Stop") { Task { await library.stopLooking(for: wish) } }.buttonStyle(.quiet).accessibilityLabel("Stop looking for \(wish.title)").accessibilityIdentifier("stop looking")
    }
}

/// Under something they asked for that hasn't been answered.
struct ChangeWords: View {
    var proposal: Proposal
    @Environment(LibraryModel.self) private var library
    @Environment(Describer.self) private var describe

    var body: some View {
        if proposal.kind == .described, proposal.addsTo == nil, let wish = library.wishes.first(where: { $0.id == proposal.id }) {
            Button(wish.build == nil ? "Change the words" : "Change the rule") { describe(wish) }.buttonStyle(.quiet).accessibilityIdentifier("change words")
        }
    }
}

/// On the page of an album they asked for: what for, and a way to change that.
struct AskedFor: View {
    var album: String
    @Environment(LibraryModel.self) private var library
    @Environment(Describer.self) private var describe

    var body: some View {
        if let wish = library.wish(behind: album) {
            VStack(alignment: .leading, spacing: 0) {
                Text(wish.build == nil ? "You asked for “\(wish.words)”." : RuleDraft(wish).summary).foregroundStyle(Color.inkSoft)
                Button(wish.build == nil ? "Change the words" : "Change the rule") { describe(wish) }.buttonStyle(.quiet).accessibilityIdentifier("change words")
            }
        }
    }
}

/// One after another, and on to the next line when there's no more room.
struct Flow: Layout {
    var spacing: CGFloat
    /// The least a line can be high.
    var shortest: CGFloat = 0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let spots = spots(subviews, in: proposal.width ?? .infinity)
        return CGSize(width: spots.map(\.maxX).max() ?? 0, height: max(shortest, spots.map(\.maxY).max() ?? 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, spot) in zip(subviews, spots(subviews, in: bounds.width)) { view.place(at: CGPoint(x: bounds.minX + spot.minX, y: bounds.minY + spot.minY), proposal: .init(spot.size)) }
    }

    private func spots(_ subviews: Subviews, in width: CGFloat) -> [CGRect] {
        var next = CGPoint.zero, tallest = shortest
        var spots: [CGRect] = [], line = 0
        // What's on one line is lined up through the middle.
        func finish() { for index in line..<spots.count { spots[index].origin.y += (tallest - spots[index].height) / 2 } }
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(.init(width: width, height: nil)) }
            if next.x > 0, next.x + size.width > width {
                finish()
                next = CGPoint(x: 0, y: next.y + tallest + spacing)
                (tallest, line) = (shortest, spots.count)
            }
            spots.append(CGRect(origin: next, size: size))
            next.x += size.width + spacing
            tallest = max(tallest, size.height)
        }
        finish()
        return spots
    }
}
