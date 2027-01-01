import Albums
import SwiftUI

/// Finds photos by who, where, when and what's in them, or by the owner's own tags.
struct SearchPage: View {
    var margin: CGFloat = 40
    var smallest: CGFloat = 150
    /// Opens the settings from the top of the page, where a phone has them.
    var settings: (() -> Void)?
    @Environment(LibraryModel.self) private var library
    @Environment(Viewer.self) private var viewer
    @Environment(Describer.self) private var describe
    @Environment(\.dynamicTypeSize) private var textSize

    private struct Question: Equatable {
        var search = WishDesk.Search.words("")
        /// Goes up when there's more to search through.
        var round = 0
    }

    @State private var desk: WishDesk?
    @State private var question = Question()
    @State private var answer: WishDesk.Answer?
    @State private var things: [WishFinder.Choice]?
    /// The request that was last taken up, so coming back to this page doesn't do it again.
    @State private var taken: UUID?
    @State private var picking = Picking()
    /// What's been done to the tags of the photos that were picked.
    @State private var steps: [TagStep] = []
    @FocusState private var isWriting: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 14) {
                    #if os(iOS)
                    if let settings { PhoneHeader(title: "Search", note: "Who, where, when, or what's in the picture.", settings: settings) } else { title }
                    #else
                    title
                    #endif
                    field.padding(.horizontal, margin)
                }
                if question.search.isEmpty { browse.padding(.horizontal, margin) } else if let answer { results(answer).padding(.horizontal, margin) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.immediately)
        .picks($picking, from: found, steps: $steps, margin: margin, isTyping: isWriting)
        #if os(iOS)
        .toolbarVisibility(picking.isOn ? .hidden : .automatic, for: .tabBar)
        #endif
        .tint(.rose)
        .onChange(of: question.search) { picking.stop(); steps = [] }
        .onChange(of: viewer.search, initial: true) { _, new in take(new) }
        .task { await open() }
        // A tag that was changed has to count right away.
        .task(id: library.tagRound) { if desk != nil { await refresh() } }
        .task(id: question) { await ask() }
    }

    private func take(_ request: Viewer.Search?) {
        guard let request, request.id != taken else { return }
        taken = request.id
        if let search = request.search { question.search = search; isWriting = false } else { isWriting = true }
    }

    // MARK: Asking

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Search").font(.display).accessibilityAddTraits(.isHeader)
            Text("Who, where, when, or what's in the picture.").foregroundStyle(Color.inkSoft)
        }
        .padding(.horizontal, margin)
    }

    private var field: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.system(size: 17)).foregroundStyle(Color.inkMute)
            TextField("Search", text: Binding { question.search.text } set: { if $0 != question.search.text { question.search = .words($0) } }, prompt: Text("dogs at the beach").foregroundStyle(Color.inkMute))
                .font(textSize.isAccessibilitySize ? .text : .heading).textFieldStyle(.plain).labelsHidden().focused($isWriting)
                .submitLabel(.search).onSubmit { isWriting = false }
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .accessibilityIdentifier("search words")
            if !question.search.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { question.search = .words(""); isWriting = true }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Color.inkMute).frame(width: 44, height: 44).contentShape(.rect).accessibilityIdentifier("clear")
            }
        }
        .frame(maxWidth: 640, minHeight: 48)
        .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
    }

    @ViewBuilder private var browse: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let desk, !desk.tags.isEmpty { cloud("Your tags", desk.tags) { .tag($0.name) } }
            if let things {
                if things.isEmpty { Text("Nothing has been read yet, so I can only look for who, where and when.").foregroundStyle(Color.inkMute) } else {
                    cloud("What turns up most", things) { .words($0.name) }
                }
            }
        }
    }

    private func cloud(_ title: String, _ choices: [WishFinder.Choice], _ search: @escaping (WishFinder.Choice) -> WishDesk.Search) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.heading).accessibilityAddTraits(.isHeader)
            Flow(spacing: 18, lines: 0) {
                ForEach(choices.prefix(60)) { choice in
                    Button { isWriting = false; question.search = search(choice) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(choice.label).font(.text.italic()).foregroundStyle(Color.rose)
                            Text(choice.count.formatted()).font(.count).foregroundStyle(Color.inkMute)
                        }
                        .frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("browse")
                }
            }
        }
    }

    // MARK: What was found

    @ViewBuilder private func results(_ answer: WishDesk.Answer) -> some View {
        let ids = found
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 20) { howMany(ids.count); if !ids.isEmpty { actions } }
                VStack(alignment: .leading, spacing: 0) {
                    howMany(ids.count)
                    if !ids.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 20) { actions }
                            VStack(alignment: .leading, spacing: 0) { actions }
                        }
                    }
                }
            }
            if case .tag = question.search { Text("Only what you tagged.").font(.small).foregroundStyle(Color.inkMute) }
            ForEach(notes(answer), id: \.self) { Text($0).font(.small).foregroundStyle(Color.inkSoft) }
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: smallest, maximum: smallest * 1.7), spacing: 4)], spacing: 4) {
            ForEach(ids, id: \.self) { id in
                PhotoButton(id: id, line: ids, points: smallest * 1.5, picking: $picking) { isWriting = false }.accessibilityIdentifier("result")
            }
        }
    }

    /// Newest first.
    private var found: [String] { question.search.isEmpty ? [] : answer?.found.sure.reversed() ?? [] }

    private func howMany(_ count: Int) -> some View {
        Text(count == 0 ? "Nothing fits" : count == 1 ? "1 photo" : "\(count.formatted()) photos").font(.heading).fixedSize().accessibilityAddTraits(.isHeader).accessibilityIdentifier("found")
    }

    /// Gone while photos are being picked, but with their room kept, or the photos would jump.
    private var actions: some View {
        Group {
            Button("Make an album of these") { makeAlbum() }.accessibilityIdentifier("make album")
            Button("Select") { isWriting = false; picking.start() }.accessibilityIdentifier("select")
        }
        .buttonStyle(.quiet).fixedSize()
        .opacity(picking.isOn ? 0 : 1).disabled(picking.isOn).accessibilityHidden(picking.isOn)
    }

    private func notes(_ answer: WishDesk.Answer) -> [String] {
        var notes = answer.wordNotes + answer.leftOutNotes(library)
        if answer.found.isVague { notes.append("I can tell someone's in these, but not who.") }
        if answer.needsReading, library.done < library.total { notes.append("I've read \(library.done.formatted()) of \(library.total.formatted()) photos, so more may turn up.") }
        return notes
    }

    private func makeAlbum() {
        switch question.search {
        case .words(let words): describe(words: words)
        case .tag(let name): describe(rule: RuleDraft(rules: [.tagged(name)]))
        }
    }

    // MARK: Working it out

    private func open() async {
        #if os(macOS)
        if question.search.isEmpty { isWriting = true }
        #endif
        await refresh()
        // Reading carries on while this is open.
        while !Task.isCancelled {
            let (read, looked) = (library.done, library.facesDone)
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            if library.done != read || library.facesDone != looked { await refresh() }
        }
    }

    private func refresh() async {
        let new = await library.desk()
        guard !Task.isCancelled else { return }
        desk = new
        question.round += 1
        let some = await Task.detached { new.things() }.value
        if !Task.isCancelled { things = some }
    }

    private func ask() async {
        guard let desk else { return }
        guard !question.search.isEmpty else { answer = nil; return }
        // Not for every letter.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        let search = question.search
        let new = await Task.detached(priority: .userInitiated) { desk.search(search) }.value
        guard !Task.isCancelled else { return }
        answer = new
        picking.keep(only: found)
    }
}

extension WishDesk.Answer {
    /// The words that couldn't be used, and why.
    var wordNotes: [String] {
        var notes: [String] = []
        if !unused.isEmpty {
            let words = unused.map { "“\($0)”" }.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
            notes.append("I left out \(words). I can't judge \(unused.count == 1 ? "that" : "those") from a photo.")
        }
        for name in unknown {
            notes.append(WishDesk.isSelf(name)
                ? "I don't know which face is yours. Name yourself under People, then use that name here."
                : WishReading.isRelation(name)
                ? "I can't tell who “\(name)” is. Use the name you gave them under People."
                : name.contains(" ")
                ? "I don't know “\(name)”. If that's a person, name them under People first. If it's a place, try the nearest town."
                : "I don't know \(name) yet. Name them under People first. If \(name) is a pet, tag a photo of them with that name, or say what kind, like “our dog”.")
        }
        for name in shared { notes.append("You know more than one \(name). Use the whole name.") }
        return notes
    }

    /// What can't be told yet about who isn't in a photo, or where it isn't from.
    @MainActor func leftOutNotes(_ library: LibraryModel) -> [String] {
        var notes: [String] = []
        let places = rules.compactMap { if case .outside(let name) = $0 { name } else { nil } }, hasPeople = rules.contains { if case .withoutPerson = $0 { true } else { false } }
        if found.unplaced > 0, !places.isEmpty {
            let isOne = found.unplaced == 1
            notes.append("\(found.unplaced.formatted()) more would fit, but \(isOne ? "has" : "have") no location saved, so \(isOne ? "it" : "they") might be from \(places.formatted(.list(type: .or).locale(Locale(identifier: "en_US")))). I've left \(isOne ? "it" : "them") out.")
        }
        if hasPeople, !library.faces.isOn {
            notes.append("Face matching is off, so I can't tell who's in newer photos. I've left those out.")
        } else if hasPeople, library.facesDone < library.total {
            notes.append("I've looked for faces in \(library.facesDone.formatted()) of \(library.total.formatted()) photos. The rest are left out until I have.")
        }
        return notes
    }
}
