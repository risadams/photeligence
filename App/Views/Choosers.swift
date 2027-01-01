import Albums
import SwiftUI

/// What the choosers share: a title, a way out, and maybe a field to search with. A Mac hangs it from its button. Elsewhere it's a
/// sheet, because a popover under its button can end up behind the keyboard.
struct Chooser<Content: View>: View {
    var title: String
    fileprivate var search: SearchLine?
    /// Whether there's something else to type in, so the keyboard needs its room.
    var hasField = false
    /// How much of a phone's screen it needs to begin with.
    var share: CGFloat = 0.5
    /// How high it is on a Mac.
    var height: CGFloat = 430
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.verticalSizeClass) private var space

    /// A phone on its side has room for two lines above the keyboard, so the search goes where the title was.
    private var isTight: Bool { space == .compact && search != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                if isTight { search } else {
                    Text(title).font(.heading).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                Button("Done") { dismiss() }.buttonStyle(.quiet).keyboardShortcut(.cancelAction).accessibilityIdentifier("chosen")
            }
            .padding(EdgeInsets(top: 12, leading: 20, bottom: 4, trailing: 20))
            if !isTight, let search { search.padding(EdgeInsets(top: 0, leading: 20, bottom: 6, trailing: 20)) }
            content
        }
        #if os(macOS)
        .frame(width: 340, height: height)
        #else
        // An iPad on its side keeps room for a keyboard that has just gone. Where there's nothing to type, none is needed.
        .ignoresSafeArea(search == nil && !hasField ? .keyboard : [], edges: .bottom)
        // Not .fitted: with that, an iPad on its side never settles once the keyboard is up.
        .presentationSizing(.form)
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.fraction(share), .large])
        .presentationBackground(Color.paper)
        #endif
        .background(Color.paper)
        .font(.text).foregroundStyle(Color.ink).tint(.rose)
    }
}

extension View {
    func chooser<Item: Identifiable>(item: Binding<Item?>, edge: Edge = .bottom, @ViewBuilder content: @escaping (Item) -> some View) -> some View {
        #if os(macOS)
        popover(item: item, arrowEdge: edge, content: content)
        #else
        sheet(item: item, content: content)
        #endif
    }
}

private struct ChoiceRow<Picture: View>: View {
    var name: String
    var detail = ""
    var count: Int?
    var isOn: Bool
    var action: () -> Void
    @ViewBuilder var picture: Picture

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                picture
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).multilineTextAlignment(.leading)
                    if !detail.isEmpty { Text(detail).font(.small).foregroundStyle(Color.inkMute) }
                }
                Spacer(minLength: 0)
                if let count { Text(count.formatted()).font(.count).foregroundStyle(Color.inkMute) }
                Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).opacity(isOn ? 1 : 0).frame(width: 18)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(isOn ? Color.paperDeep : .clear, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("choice")
    }
}

private struct SearchLine: View {
    var prompt: String
    @Binding var text: String
    var submit: () -> Void = {}

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 14)).foregroundStyle(Color.inkMute)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Color.inkMute)).textFieldStyle(.plain).labelsHidden().autocorrectionDisabled()
                .submitLabel(.done).onSubmit(submit).accessibilityIdentifier("search")
        }
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
    }
}

private struct ChoiceList<Rows: View>: View {
    @ViewBuilder var rows: Rows
    var body: some View {
        ScrollView { LazyVStack(alignment: .leading, spacing: 2) { rows }.padding(EdgeInsets(top: 4, leading: 8, bottom: 20, trailing: 8)) }.scrollDismissesKeyboard(.interactively)
    }
}

private struct Aside: View {
    var text: String
    var body: some View { Text(text).font(.small).foregroundStyle(Color.inkSoft).padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading) }
}

struct PeopleChooser: View {
    @Binding var draft: RuleDraft
    var desk: WishDesk?
    var leavesOut: Bool
    @Environment(LibraryModel.self) private var library

    var body: some View {
        Chooser(title: leavesOut ? "Leave out who?" : "Who's in it?") {
            ChoiceList {
                if library.namedPeople.isEmpty {
                    Aside(text: library.faces.isOn
                        ? "Nobody has a name yet. Name someone under People and they'll be here."
                        : "Face matching is off. Turn it on under People and name someone, and they'll be here.")
                }
                ForEach(library.namedPeople, id: \.proposal) { person in
                    let rule: Wish.Rule = leavesOut ? .withoutPerson(person.title) : .person(person.title)
                    ChoiceRow(name: person.title, count: desk?.finder.count(person.title), isOn: draft.rules.contains(rule)) { draft.toggle(rule) } picture: {
                        Group {
                            if let face = library.faces.face(of: person.proposal) { FaceImage(face: face) } else { AssetImage(id: person.added.min() ?? "", points: 36).clipShape(.circle) }
                        }
                        .frame(width: 36, height: 36)
                    }
                }
            }
        }
    }
}

struct PlaceChooser: View {
    @Binding var draft: RuleDraft
    var places: [WishFinder.Choice]?
    var leavesOut: Bool
    @State private var search = ""

    var body: some View {
        Chooser(title: leavesOut ? "Leave out where?" : "Where was it?", search: places?.isEmpty == false ? SearchLine(prompt: "Find a place", text: $search) : nil) {
            ChoiceList {
                if let places {
                    let words = search.trimmingCharacters(in: .whitespaces)
                    let some = words.isEmpty ? places : places.filter { $0.name.localizedStandardContains(words) || $0.detail.localizedStandardContains(words) }
                    if places.isEmpty { Aside(text: "None of your photos have a location saved.") } else if some.isEmpty { Aside(text: "None of your photos are from “\(words)”.") }
                    ForEach(some) { place in
                        let rule: Wish.Rule = leavesOut ? .outside(place.name) : .place(place.name)
                        ChoiceRow(name: place.name, detail: place.detail, count: place.count, isOn: draft.rules.contains(rule)) { draft.toggle(rule) } picture: {}
                    }
                } else {
                    ProgressView().controlSize(.small).padding(12)
                }
            }
        }
    }
}

struct ThingChooser: View {
    @Binding var draft: RuleDraft
    var things: [WishFinder.Choice]?
    var desk: WishDesk?
    var leavesOut: Bool
    @State private var search = ""
    /// What was made of the search, and how many photos that fits.
    @State private var typed: (rules: [Wish.Rule], count: Int)?

    private var words: String { search.trimmingCharacters(in: .whitespaces) }
    private var own: [WishFinder.Choice] { (desk?.tags ?? []).filter { words.isEmpty || $0.name.localizedStandardContains(words) } }
    private func rule(_ rule: Wish.Rule) -> Wish.Rule { leavesOut ? .without(rule.name) : rule }

    var body: some View {
        Chooser(title: leavesOut ? "Leave out what?" : "What's in the picture?", search: SearchLine(prompt: "Anything you'd see in it", text: $search) { if let typed { add(typed.rules) } }) {
            ChoiceList {
                if let typed, !words.isEmpty {
                    if typed.rules.isEmpty {
                        Aside(text: "I can't look for “\(words)”. Try something you'd see in the picture.")
                    } else if !(things ?? []).contains(where: { typed.rules == [.shows($0.name)] }), !own.contains(where: { typed.rules == [.tagged($0.name)] }) {
                        ChoiceRow(name: "“\(typed.rules.map(\.name).joined(separator: ", "))”", count: typed.count, isOn: typed.rules.allSatisfy { draft.rules.contains(rule($0)) }) { toggle(typed.rules) } picture: {}
                    }
                }
                if !own.isEmpty {
                    if words.isEmpty { Aside(text: "Your tags") }
                    ForEach(own) { tag in
                        ChoiceRow(name: tag.name, detail: words.isEmpty ? "" : "Your tag", count: tag.count, isOn: draft.rules.contains(rule(.tagged(tag.name)))) { draft.toggle(rule(.tagged(tag.name))) } picture: {}
                    }
                }
                if let things {
                    let some = words.isEmpty ? things : things.filter { $0.name.localizedStandardContains(words) }
                    if things.isEmpty, words.isEmpty { Aside(text: "Nothing has been read yet, so I can't say what turns up most. You can still type something.") }
                    if !some.isEmpty, words.isEmpty { Aside(text: "What turns up most") }
                    ForEach(some) { thing in
                        ChoiceRow(name: thing.label, count: thing.count, isOn: draft.rules.contains(rule(.shows(thing.name)))) { draft.toggle(rule(.shows(thing.name))) } picture: {}
                    }
                } else {
                    ProgressView().controlSize(.small).padding(12)
                }
            }
        }
        .task(id: desk == nil ? "" : words) {
            guard let desk, !words.isEmpty else { typed = nil; return }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let words = words
            let new = await Task.detached { desk.look(for: words) }.value
            if !Task.isCancelled { typed = new }
        }
    }

    private func add(_ rules: [Wish.Rule]) { for one in rules where !draft.rules.contains(rule(one)) { draft.toggle(rule(one)) } }

    private func toggle(_ rules: [Wish.Rule]) {
        if rules.allSatisfy({ draft.rules.contains(rule($0)) }) { for one in rules { draft.toggle(rule(one)) } } else { add(rules) }
    }
}

struct TimeChooser: View {
    /// The one being changed.
    var old: Wish.Rule?
    var years: [WishFinder.Choice]
    var desk: WishDesk?
    var save: (Wish.Rule) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var hasFirst: Bool
    @State private var hasLast: Bool
    @State private var first: Date
    @State private var last: Date
    @State private var months: Set<Int>
    @State private var count: Int?

    init(old: Wish.Rule?, years: [WishFinder.Choice], desk: WishDesk?, save: @escaping (Wish.Rule) -> Void) {
        self.old = old
        self.years = years
        self.desk = desk
        self.save = save
        var period: Wish.Period?
        if case .time(let was) = old { period = was }
        let days = period?.days()
        _hasFirst = State(initialValue: days?.first != nil)
        _hasLast = State(initialValue: days?.last != nil)
        _first = State(initialValue: days?.first ?? desk?.photos.first?.date ?? .now)
        _last = State(initialValue: days?.last ?? desk?.photos.last?.date ?? .now)
        _months = State(initialValue: period?.months ?? [])
    }

    private struct Asked: Equatable {
        var period: Wish.Period?
        /// It can be open before the library is.
        var isReady: Bool
    }

    private func label(_ period: Wish.Period) -> some View {
        Text(period.label.prefix(1).uppercased() + period.label.dropFirst()).font(.small.weight(.medium)).accessibilityIdentifier("time")
    }
    @ViewBuilder private var howMany: some View {
        if let count { Text("\(count.formatted()) photo\(count == 1 ? "" : "s")").font(.count).foregroundStyle(Color.inkMute) }
    }

    private var period: Wish.Period? { Wish.Period(from: hasFirst ? first : nil, to: hasLast ? last : nil, months: months) }

    var body: some View {
        Chooser(title: "When was it?", share: 0.72, height: 530) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !years.isEmpty {
                        // Older ones can be picked by date.
                        Flow(spacing: 2) { ForEach(years.prefix(8)) { year in Pill(name: year.name, isOn: isWhole(year.name)) { pick(year.name) }.accessibilityIdentifier("year \(year.name)") } }
                            .padding(.leading, -12)
                    }
                    VStack(spacing: 4) { date("From", $hasFirst, $first); date("Until", $hasLast, $last) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Only in these months").font(.small).foregroundStyle(Color.inkMute)
                        Grid(alignment: .leading, horizontalSpacing: 2, verticalSpacing: 0) {
                            let across = textSize.isAccessibilitySize ? 3 : 4
                            ForEach(0..<12 / across, id: \.self) { row in
                                GridRow {
                                    ForEach(row * across + 1...(row + 1) * across, id: \.self) { month in
                                        Pill(name: Self.short[month - 1], isOn: months.contains(month)) { months.formSymmetricDifference([month]) }
                                            .accessibilityLabel(Self.long[month - 1]).accessibilityIdentifier("month \(month)")
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                        }
                        .padding(.leading, -12)
                    }
                }
                .padding(EdgeInsets(top: 4, leading: 20, bottom: 12, trailing: 20))
            }
            .accessibilityIdentifier("times")
            VStack(alignment: .leading, spacing: 6) {
                if let period {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) { label(period); Spacer(minLength: 0); howMany }
                        VStack(alignment: .leading, spacing: 2) { label(period); howMany }
                    }
                }
                Button(old == nil ? "Add this time" : "Use this time") {
                    guard let period else { return }
                    save(.time(period))
                    dismiss()
                }
                .buttonStyle(.primaryWide).disabled(period == nil).accessibilityIdentifier("use time")
            }
            .padding(EdgeInsets(top: 8, leading: 20, bottom: 14, trailing: 20))
        }
        .task(id: Asked(period: period, isReady: desk != nil)) {
            guard let desk, let period else { count = nil; return }
            let new = await Task.detached { desk.count(.time(period)) }.value
            if !Task.isCancelled { count = new }
        }
    }

    private static let long = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    private static let short = long.map { String($0.prefix(3)) }

    private func date(_ name: String, _ isOn: Binding<Bool>, _ day: Binding<Date>) -> some View {
        Toggle(isOn: isOn) {
            HStack {
                Text(name)
                Spacer(minLength: 8)
                if isOn.wrappedValue { DatePicker(name, selection: day, displayedComponents: .date).labelsHidden().datePickerStyle(.compact) }
            }
        }
        .frame(minHeight: 44)
        .accessibilityIdentifier("has \(name)")
    }

    private func ends(of year: String) -> (first: Date, last: Date)? {
        let calendar = Proposer.calendar
        guard let year = Int(year), let first = calendar.date(from: DateComponents(year: year, month: 1, day: 1)), let last = calendar.date(from: DateComponents(year: year, month: 12, day: 31)) else { return nil }
        return (first, last)
    }

    private func isWhole(_ year: String) -> Bool {
        guard hasFirst, hasLast, let ends = ends(of: year) else { return false }
        return Proposer.calendar.isDate(first, inSameDayAs: ends.first) && Proposer.calendar.isDate(last, inSameDayAs: ends.last)
    }

    /// Sets the dates to that year, or takes them off again.
    private func pick(_ year: String) {
        guard !isWhole(year), let ends = ends(of: year) else { (hasFirst, hasLast) = (false, false); return }
        (first, last, hasFirst, hasLast) = (ends.first, ends.last, true, true)
    }
}
