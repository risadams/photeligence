import Albums
import SwiftUI

/// Photos that are in the library more than once, or nearly. The owner picks the ones they don't need, and those go into
/// an album for them to delete in Photos.
struct DuplicatesView: View {
    var margin: CGFloat = 40
    var smallest: CGFloat = 170
    @Environment(LibraryModel.self) private var library
    @Environment(\.dynamicTypeSize) private var textSize
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var height
    #endif
    /// The extras in each set, where the owner has changed what was selected.
    @State private var chosen: [String: Set<String>] = [:]
    @State private var isWorking = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 34) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Duplicates").font(.display).accessibilityAddTraits(.isHeader)
                    Text("I only find them. Deleting is up to you, in Photos.").font(.small).foregroundStyle(Color.inkMute)
                }
                // Once they've been deleted in Photos, or just the album has, there's nothing left to say.
                if let item = library.outcome(of: Decision.extras), library.made.contains(where: { $0.isExtras && $0.count > 0 }) { outcome(item) }
                if let progress = library.duplicates.progress {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Comparing your photos").foregroundStyle(Color.inkSoft)
                        ProgressLine(done: progress.done, total: progress.total)
                    }
                    .frame(maxWidth: 420)
                } else if library.lookalikes.isEmpty {
                    Text(nothing)
                        .foregroundStyle(Color.inkMute).accessibilityIdentifier("no duplicates")
                }
                section("The same photo, more than once", "I've selected the spare copies and kept the best one. \(tap) a photo to change that.", "copies", library.lookalikes.filter(\.isMarked))
                section("Nearly the same", "You'd know better than me which of these is the good one. \(tap) the ones you don't need, or select them all and I'll keep the biggest from each set, and any favorites.", "takes", library.lookalikes.filter { !$0.isMarked && !$0.isText })
                section("Check these for words", "Two screenshots or two letters can look alike and say different things, and I'd miss it. A pale photo can end up here too.", "pages", library.lookalikes.filter { !$0.isMarked && $0.isText })
            }
            .frame(maxWidth: 1100, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 0, leading: margin, bottom: 32, trailing: margin))
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if count > 0 { decision } }
        .tint(.rose)
    }

    #if os(macOS)
    private let tap = "Click"
    #else
    private let tap = "Tap"
    #endif

    private var nothing: String {
        if !library.wantsReading { return "I look for these while I'm reading, and reading is paused." }
        if !library.duplicates.hasCompared { return "Comparing your photos." }
        return library.duplicates.found.isEmpty ? "Nothing's in here twice." : "You've been through them all. If more turn up, they'll be here."
    }

    // MARK: Choosing

    private func extras(in set: Lookalikes) -> Set<String> {
        library.isKept(set) ? [] : set.lettingGo(of: chosen[set.id] ?? set.extras, library.duplicates.facts)
    }

    private var count: Int { library.lookalikes.reduce(0) { $0 + extras(in: $1).count } }

    /// One always stays. Marking the last one that would keeps another instead, so with two photos a tap swaps them.
    private func toggle(_ photo: String, in set: Lookalikes) {
        guard !library.isKept(set) else { return }
        var extras = extras(in: set)
        if extras.remove(photo) == nil {
            extras.insert(photo)
            if extras.count == set.photos.count, let other = Lookalikes.best(of: set.photos.filter { $0 != photo }, library.duplicates.facts) { extras.remove(other) }
        }
        chosen[set.id] = extras
    }

    // MARK: Sets

    @ViewBuilder private func section(_ title: String, _ note: String, _ name: String, _ sets: [Lookalikes]) -> some View {
        if !sets.isEmpty {
            let open = sets.filter { !library.isKept($0) }, most = open.map { (set: $0.id, extras: $0.lettingGoOfMost(extras(in: $0), library.duplicates.facts)) }
            let all = most.reduce(0) { $0 + $1.extras.count }, isAll = all == open.reduce(0) { $0 + extras(in: $1).count }
            VStack(alignment: .leading, spacing: 4) {
                Color.paperEdge.frame(height: 1).padding(.bottom, 14)
                Text(title).font(.title).accessibilityAddTraits(.isHeader)
                Text(note).foregroundStyle(Color.inkSoft)
                // One is quicker to tap.
                if all > 1 {
                    Button(isAll ? "Select none" : "Select all \(all.formatted())") { for (set, extras) in most { chosen[set] = isAll ? [] : extras } }
                        .buttonStyle(.quiet).disabled(isWorking).accessibilityIdentifier("select all \(name)")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            ForEach(sets) { row($0) }
        }
    }

    private func row(_ set: Lookalikes) -> some View {
        let isKept = library.isKept(set), extras = extras(in: set)
        let heading = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        return VStack(alignment: .leading, spacing: 8) {
            heading {
                VStack(alignment: .leading, spacing: 0) {
                    Text(set.first.formatted(date: .long, time: .omitted)).font(.heading).accessibilityAddTraits(.isHeader)
                    Text(isKept ? "Keeping \(set.all)." : set.story).font(.small).foregroundStyle(Color.inkMute)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button(isKept ? "Ask me again" : "Keep \(set.all)") {
                    chosen[set.id] = nil
                    act { if isKept { await library.askAgain(about: set) } else { await library.keepAll(of: set) } }
                }
                .buttonStyle(.quiet).fixedSize().accessibilityIdentifier(isKept ? "ask again" : "keep all")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: smallest, maximum: 260), spacing: 10, alignment: .top)], alignment: .leading, spacing: 14) {
                ForEach(set.photos, id: \.self) { photo in tile(photo, in: set, isExtra: extras.contains(photo), isKept: isKept) }
            }
        }
        .disabled(isWorking)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("set")
    }

    private func tile(_ photo: String, in set: Lookalikes, isExtra: Bool, isKept: Bool) -> some View {
        let facts = library.duplicates.facts[photo]
        // The whole photo, because what's different may be at its edge.
        let shape = facts.map { min(2, max(0.56, Double($0.width) / Double(max(1, $0.height)))) } ?? 4 / 3
        return Button { toggle(photo, in: set) } label: {
            VStack(alignment: .leading, spacing: 5) {
                AssetImage(id: photo, points: 260)
                    .opacity(isExtra ? 0.28 : 1)
                    .overlay { if isExtra { Text("extra").font(.hand) } }
                    .aspectRatio(shape, contentMode: .fit)
                    .overlay(alignment: .bottomTrailing) { if !isKept { PickMark(isPicked: isExtra) } }
                    .clipShape(.rect(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 1) {
                    if let facts { Text(verbatim: "\(facts.width) × \(facts.height)") }
                    if let notes = notes(photo, facts, in: set) { Text(notes).multilineTextAlignment(.leading) }
                }
                .font(.count).foregroundStyle(Color.inkMute)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .looksCloser(photo, among: set.photos)
        .accessibilityElement(children: .combine)
        .accessibilityLabel((library.taken[photo].map { "Photo from \($0.formatted(date: .long, time: .shortened))" } ?? "Photo") + (notes(photo, facts, in: set).map { ", \($0)" } ?? ""))
        .accessibilityValue(isExtra ? "Extra" : "Keeping")
        .accessibilityAddTraits(isExtra ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("lookalike")
    }

    /// What would be lost with this one, and when it was saved if that wasn't the same day.
    private func notes(_ photo: String, _ facts: Lookalikes.Facts?, in set: Lookalikes) -> String? {
        var notes: [String] = []
        if let date = library.taken[photo], !Calendar.current.isDate(date, inSameDayAs: set.first) { notes.append(date.formatted(date: .abbreviated, time: .omitted)) }
        if let facts {
            if facts.isFavorite { notes.append("favorite") }
            if facts.isEdited { notes.append("edited") }
            if facts.isLive { notes.append("live") }
            if let album = facts.albums.first { notes.append(facts.albums.count == 1 ? "in \(album)" : "in \(facts.albums.count) albums") }
        }
        return notes.isEmpty ? nil : notes.joined(separator: ", ")
    }

    // MARK: Deciding

    /// A phone on its side has no height to spare.
    private var isShort: Bool {
        #if os(iOS)
        height == .compact
        #else
        false
        #endif
    }

    private var decision: some View {
        VStack(spacing: 2) {
            Button(library.made.contains(where: \.isExtras) ? "Add \(count.formatted()) to the album of extras" : "Put \(count.formatted()) extra\(count == 1 ? "" : "s") in an album") {
                let answers = library.lookalikes.map { (set: $0, extras: extras(in: $0)) }.filter { !$0.extras.isEmpty }
                act {
                    await library.setAside(answers)
                    chosen = [:]
                }
            }
            #if os(iOS)
            .buttonStyle(.primaryWide)
            #else
            .buttonStyle(.primary)
            #endif
            .disabled(isWorking)
            .accessibilityIdentifier("set aside")
            if !isShort { Text("They stay in your library until you delete them.").font(.small).foregroundStyle(Color.inkMute) }
        }
        .frame(maxWidth: 560)
        .padding(EdgeInsets(top: 10, leading: margin, bottom: 10, trailing: margin))
        .frame(maxWidth: .infinity)
        .background(Color.paper.ignoresSafeArea())
        .overlay(alignment: .top) { Color.paperEdge.frame(height: 1) }
    }

    private func outcome(_ item: LibraryModel.Settled) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("they're in Photos").font(.hand).foregroundStyle(item.proposal.tone)
            Text(item.message).foregroundStyle(Color.inkSoft).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("outcome")
            UndoButton(item: item)
        }
        .frame(maxWidth: 560, alignment: .leading)
    }

    /// Two quick taps mustn't make two albums.
    private func act(_ work: @escaping () async -> Void) {
        guard !isWorking else { return }
        isWorking = true
        Task {
            await work()
            isWorking = false
        }
    }
}

extension Lookalikes {
    /// The app was sure enough to mark some of them.
    var isMarked: Bool { !extras.isEmpty }

    var all: String { photos.count == 2 ? "both" : "all \(photos.count.formatted())" }

    /// How they come to be alike.
    var story: String {
        let apart = last.timeIntervalSince(first)
        if isText, hasCopies { return photos.count == 2 ? "Two that look the same." : "\(photos.count.formatted()) that look the same." }
        if copies.contains(where: { $0.count == photos.count }) { return photos.count == 2 ? "Saved twice." : "Saved \(photos.count.formatted()) times." }
        if hasCopies { return "Some are copies, and some are nearly the same." }
        // Longer than takes can be apart, so the same picture with something done to it.
        guard apart < 60 * Double(photos.count) else { return "The same picture, changed a little." }
        guard apart >= 1 else { return "Taken in the same second." }
        let time = Duration.seconds(apart.rounded()).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
        return photos.count == 2 ? "Taken \(time) apart." : "\(photos.count.formatted()) taken within \(time)."
    }
}

extension LibraryModel.Settled {
    /// Where to go to get rid of the extras. The app never deletes a photo itself.
    static var howToDelete: String {
        #if os(macOS)
        "To delete them, open that album in Photos, select them all and press Command-Delete. The Delete key by itself only takes them out of the album."
        #else
        "To delete them, open that album in Photos, select them all, tap the trash, then Delete."
        #endif
    }
}

extension LibraryModel {
    /// One line on what's waiting there. Nil if nothing is.
    var duplicatesNews: String? {
        let open = lookalikes.filter { !isKept($0) }, spare = open.reduce(0) { $0 + $1.extras.count }, alike = open.count { !$0.isMarked }
        let copies = "\(spare.formatted()) spare cop\(spare == 1 ? "y" : "ies")", sets = "\(alike.formatted()) set\(alike == 1 ? "" : "s") of near twins"
        return switch (spare, alike) {
        case (0, 0): nil
        case (_, 0): copies
        case (0, _): sets
        default: "\(copies), and \(sets)"
        }
    }
}
