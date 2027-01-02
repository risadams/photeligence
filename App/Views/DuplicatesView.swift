import Albums
import SwiftUI

/// Photos that are in the library more than once, and on a list of their own, several tries at one shot. The owner picks the ones
/// they don't need, and those go into an album for them to delete in Photos.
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
    /// Which list the owner asked for. Until then, whichever has something in it, wherever the slider is: it mustn't turn into the
    /// other list while it's being moved.
    @State private var picked: Lookalikes.Kind?

    private var kind: Lookalikes.Kind { picked ?? (library.lookalikes.isEmpty && library.hasTries ? .takes : .same) }
    private var sets: [Lookalikes] { kind == .same ? library.lookalikes : library.takes }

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
                        Text(progress.isClose ? "Looking closer at the ones that may be the same" : "Comparing your photos").foregroundStyle(Color.inkSoft)
                        ProgressLine(done: progress.done, total: progress.total)
                    }
                    .frame(maxWidth: 420)
                }
                if library.duplicates.hasCompared || !(library.lookalikes.isEmpty && library.takes.isEmpty) {
                    lists
                    if kind == .same { same } else { takes }
                } else if library.duplicates.progress == nil {
                    Text(library.wantsReading ? "Comparing your photos." : "I look for these while I'm reading, and reading is paused.").foregroundStyle(Color.inkMute)
                }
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

    // MARK: Lists

    private var lists: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 2) {
                FilterPill(name: "Look the same", count: library.lookalikes.count { !library.isKept($0) }, isOn: kind == .same) { picked = .same }.accessibilityIdentifier("show same")
                FilterPill(name: "Taken seconds apart", count: library.takes.count { !library.isKept($0) }, isOn: kind == .takes) { picked = .takes }.accessibilityIdentifier("show takes")
            }
        }
        .scrollIndicators(.hidden)
        // Lines the word up with the page, not the shape behind it.
        .contentMargins(.horizontal, margin - 12, for: .scrollContent)
        .padding(.horizontal, -margin)
        .padding(.bottom, -14)
    }

    @ViewBuilder private var same: some View {
        let sure = sets.filter(\.isMarked), unsure = sets.filter { !$0.isMarked }
        section(nil, "I keep the one with the highest resolution, and I've selected the rest. \(tap) a photo to change that.", "copies", sure)
        section(sure.isEmpty ? nil : "Check these yourself", "They look the same, but something may set them apart, like an edit, a favorite, or a word I'd miss. So I haven't selected any.", "unsure", unsure)
        if sets.isEmpty { Text(library.duplicates.same.isEmpty ? "Nothing's in here twice." : "You've been through them all. If more turn up, they'll be here.").foregroundStyle(Color.inkMute).accessibilityIdentifier("no duplicates") }
        if library.duplicates.unseen > 0, library.duplicates.progress == nil {
            Text("\(library.duplicates.unseen.formatted()) more may look the same as another, but they're only in iCloud. \(!library.downloads ? "I can check them if you let me download what's only in iCloud." : library.hasPower ? "I'll try again next time you open the app." : "I'll check them while it's charging.")")
                .font(.small).foregroundStyle(Color.inkMute).accessibilityIdentifier("unseen")
        }
    }

    @ViewBuilder private var takes: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Up to \(Self.time(library.duplicates.seconds)) apart").font(.heading).accessibilityIdentifier("how far apart")
            howFarApart
            if sets.isEmpty {
                Text("Nothing was taken that close together.\(library.hasTries ? " Move the slider to look further apart." : "")")
                    .foregroundStyle(Color.inkMute).accessibilityIdentifier("no takes")
            }
        }
        // It belongs to what's right under it.
        .padding(.bottom, sets.isEmpty ? 0 : -22)
        section(nil, "These aren't copies, so which to keep is up to you. \(tap) the ones you don't need, or select them all and I'll keep one from each set, and any favorites.", "takes", sets)
    }

    /// Goes second by second at first, where each one counts, and in bigger steps further on.
    private var howFarApart: some View {
        let stops = Duplicates.windows, seconds = library.duplicates.seconds
        let stop = Binding { Double(stops.firstIndex(of: seconds) ?? 0) } set: { stop in
            let seconds = stops[min(stops.count - 1, max(0, Int(stop.rounded())))]
            if seconds != library.duplicates.seconds { library.duplicates.seconds = seconds }
        }
        // In big text they'd leave so little room that it's hard to stop where you want. The line above says the time anyway.
        let hasEnds = !textSize.isAccessibilitySize
        return HStack(spacing: 10) {
            if hasEnds { Text("1 sec").accessibilityHidden(true) }
            Slider(value: stop, in: 0...Double(stops.count - 1), step: 1) { Text("How far apart") }
                .labelsHidden()
                .accessibilityValue(Self.time(seconds))
                .accessibilityIdentifier("seconds apart")
            if hasEnds { Text("1 min").accessibilityHidden(true) }
        }
        .font(.small).foregroundStyle(Color.inkMute)
        .frame(maxWidth: 420)
    }

    private static func time(_ seconds: Int) -> String { Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .wide)) }

    // MARK: Choosing

    private func extras(in set: Lookalikes) -> Set<String> {
        library.isKept(set) ? [] : set.lettingGo(of: chosen[set.id] ?? set.extras, library.duplicates.facts)
    }

    /// On the list that's showing. What's selected on the other one waits there.
    private var count: Int { sets.reduce(0) { $0 + extras(in: $1).count } }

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

    @ViewBuilder private func section(_ title: String?, _ note: String, _ name: String, _ sets: [Lookalikes]) -> some View {
        if !sets.isEmpty {
            let open = sets.filter { !library.isKept($0) }, most = open.map { (set: $0.id, extras: $0.lettingGoOfMost(extras(in: $0), library.duplicates.facts)) }
            let all = most.reduce(0) { $0 + $1.extras.count }, isAll = all == open.reduce(0) { $0 + extras(in: $1).count }
            VStack(alignment: .leading, spacing: 4) {
                if let title {
                    Color.paperEdge.frame(height: 1).padding(.bottom, 14)
                    Text(title).font(.title).accessibilityAddTraits(.isHeader)
                }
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
                let answers = sets.map { (set: $0, extras: extras(in: $0)) }.filter { !$0.extras.isEmpty }
                // Once this list is done, it shouldn't jump to the other.
                picked = kind
                act {
                    await library.setAside(answers)
                    for answer in answers { chosen[answer.set.id] = nil }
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
        if kind == .same {
            if copies.contains(where: { $0.count == photos.count }) { return photos.count == 2 ? "Saved twice." : "Saved \(photos.count.formatted()) times." }
            switch doubt {
            case .words: return "There may be words in these, and one could have changed."
            case .moments: return "Some were taken seconds apart, so they may not be copies."
            case nil: break
            }
            return hasCopies ? "Some are copies, and some look edited." : "The same picture, but the light or color is different."
        }
        guard apart.rounded() >= 1 else { return photos.count == 2 ? "Taken less than a second apart." : "\(photos.count.formatted()) taken within a second." }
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
    /// One line on what's waiting there. Nil if nothing is. Tries at one shot only get a mention when there's nothing else.
    var duplicatesNews: String? {
        let open = lookalikes.filter { !isKept($0) }, spare = open.reduce(0) { $0 + $1.extras.count }, tries = takes.count { !isKept($0) }
        if spare > 0 { return "\(spare.formatted()) spare cop\(spare == 1 ? "y" : "ies")" }
        if !open.isEmpty { return "\(open.count.formatted()) to check" }
        if tries > 0 { return tries == 1 ? "One shot you took more than once" : "\(tries.formatted()) shots you took more than once" }
        // On an iPhone this line is the only way to the slider, so it can't go just because nothing's as close together as that says.
        let more = mostTries.count { !isKept($0) }
        return more == 0 ? nil : more == 1 ? "One shot you took again within a minute" : "\(more.formatted()) shots you took again within a minute"
    }
}
