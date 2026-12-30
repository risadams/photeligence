import Albums
import SwiftUI

/// A rule and its parts: who, where, when, what's in the picture, and what to leave out.
struct RuleForm: View {
    @Binding var draft: RuleDraft
    var answer: WishDesk.Answer
    /// Nil until they've been counted.
    var choices: WishDesk.Choices?
    var things: [WishFinder.Choice]?
    var desk: WishDesk?

    private enum Part: Hashable, Identifiable {
        case someone, place, time(Wish.Rule?), thing, notSomeone, notPlace, notThing
        var id: Self { self }
    }
    @State private var choosing: Part?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("Who") {
                Flow(spacing: 8, shortest: 44) { chips(draft.people); add("Add someone", .someone) }
                if draft.people.count > 1 { either(draft.people, $draft.build.anyPerson, "person") }
            }
            row("Where") {
                Flow(spacing: 8, shortest: 44) { chips(draft.places); add("Add a place", .place) }
                if draft.places.count > 1 { note("Any of these will do.") }
            }
            row("When") {
                Flow(spacing: 8, shortest: 44) {
                    ForEach(draft.times) { time in
                        chip(time) { choosing = .time(time) }.chooser(item: open { $0 == .time(time) }, content: chooser)
                    }
                    add("Add a time", .time(nil))
                }
                if draft.times.count > 1 { note("Any of these will do.") }
            }
            row("What") {
                Flow(spacing: 8, shortest: 44) { chips(draft.things); add("Add something", .thing) }
                if draft.things.count > 1 { either(draft.things, $draft.build.anyThing, "thing") }
            }
            row("Leave out", isLast: true) {
                Flow(spacing: 8, shortest: 44) {
                    chips(draft.leftOut)
                    Menu {
                        Button("Someone") { choosing = .notSomeone }
                        Button("A place") { choosing = .notPlace }
                        Button("Something in the picture") { choosing = .notThing }
                    } label: {
                        adder("Leave something out")
                    }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: true)
                    .accessibilityIdentifier("add leave out")
                    .chooser(item: open { [.notSomeone, .notPlace, .notThing].contains($0) }, content: chooser)
                }
            }
        }
    }

    private func row(_ title: String, isLast: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return VStack(spacing: 0) {
            layout {
                Text(title).font(.small.weight(.medium)).frame(width: textSize.isAccessibilitySize ? nil : 72, alignment: .leading).frame(minHeight: 44)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 0) { content() }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 6)
            if !isLast { Color.paperEdge.frame(height: 1) }
        }
    }

    // MARK: What's in it

    private func chips(_ rules: [Wish.Rule]) -> some View { ForEach(rules) { chip($0) } }

    private func chip(_ rule: Wish.Rule, change: (() -> Void)? = nil) -> some View {
        // What's left out has no count: how many photos aren't of something says little.
        RuleChip(rule: rule, name: rule.name, count: rule.leavesOut || !answer.rules.contains(rule) ? nil : answer.found.counts[rule] ?? 0, change: change) { draft.toggle(rule) }
    }

    private func either(_ rules: [Wish.Rule], _ isAny: Binding<Bool>, _ id: String) -> some View {
        let names = rules.map(\.name), english = Locale(identifier: "en_US")
        return Flow(spacing: 2) {
            Pill(name: names.formatted(.list(type: .and).locale(english)), isOn: !isAny.wrappedValue) { isAny.wrappedValue = false }.accessibilityIdentifier("all \(id)")
            Pill(name: names.formatted(.list(type: .or).locale(english)), isOn: isAny.wrappedValue) { isAny.wrappedValue = true }.accessibilityIdentifier("any \(id)")
        }
        .padding(.leading, -12)
    }

    private func note(_ text: String) -> some View { Text(text).font(.small).foregroundStyle(Color.inkMute).padding(.bottom, 8) }

    // MARK: Adding to it

    private func add(_ name: String, _ part: Part) -> some View {
        Button { choosing = part } label: { adder(name) }
            .buttonStyle(.plain)
            .accessibilityIdentifier("add \(part == .someone ? "who" : part == .place ? "where" : part == .thing ? "what" : "when")")
            .chooser(item: open { $0 == part }, content: chooser)
    }

    private func adder(_ name: String) -> some View {
        HStack(spacing: 6) { Image(systemName: "plus").font(.system(size: 11, weight: .semibold)); Text(name).font(.small.italic()) }
            .foregroundStyle(Color.rose).padding(.trailing, 8).frame(minHeight: 44).contentShape(.rect)
    }

    /// Each chooser hangs from the button that opened it.
    private func open(_ isMine: @escaping (Part) -> Bool) -> Binding<Part?> {
        Binding { choosing.flatMap { isMine($0) ? $0 : nil } } set: { if $0 == nil, let part = choosing, isMine(part) { choosing = nil } }
    }

    @ViewBuilder private func chooser(_ part: Part) -> some View {
        switch part {
        case .someone: PeopleChooser(draft: $draft, desk: desk, leavesOut: false)
        case .notSomeone: PeopleChooser(draft: $draft, desk: desk, leavesOut: true)
        case .place: PlaceChooser(draft: $draft, places: choices?.places, leavesOut: false)
        case .notPlace: PlaceChooser(draft: $draft, places: choices?.places, leavesOut: true)
        case .thing: ThingChooser(draft: $draft, things: things, desk: desk, leavesOut: false)
        case .notThing: ThingChooser(draft: $draft, things: things, desk: desk, leavesOut: true)
        case .time(let old): TimeChooser(old: old, years: choices?.years ?? [], desk: desk) { draft.replace(old, with: $0) }
        }
    }
}

private extension View {
    func chooser<Item: Identifiable>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> some View) -> some View {
        #if os(macOS)
        popover(item: item, arrowEdge: .bottom, content: content)
        #else
        sheet(item: item, content: content)
        #endif
    }
}

/// One part of what was asked for, with a way to take it off.
struct RuleChip: View {
    var rule: Wish.Rule
    var name: String
    var count: Int?
    /// Set when a tap on the name changes it.
    var change: (() -> Void)?
    var remove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let change {
                Button(action: change) { words.frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Change \(name)").accessibilityIdentifier("change time")
            } else {
                words
            }
            Button("Take off", systemImage: "xmark", action: remove)
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.rose)
                .frame(width: 32, height: 44).contentShape(.rect)
                .accessibilityLabel("Take off \(name)").accessibilityIdentifier("take off")
        }
        .padding(.leading, 14)
        .padding(.vertical, -3)
        .background(Color.paperWarm, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.paperEdge, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(count.map { "\(name), fits \($0.formatted()) photo\($0 == 1 ? "" : "s")" } ?? name)
        .accessibilityIdentifier("rule")
    }

    private var words: some View {
        HStack(spacing: 8) {
            Circle().fill(rule.tone).frame(width: 9, height: 9)
            Text(name).font(.small).multilineTextAlignment(.leading)
            if let count { Text(count.formatted()).font(.count).foregroundStyle(Color.inkMute) }
        }
    }
}

/// One of a few to pick from. The one that's picked is ink on deeper paper.
struct Pill: View {
    var name: String
    var isOn: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(name).font(isOn ? .small.weight(.medium) : .small).foregroundStyle(isOn ? Color.ink : .inkSoft).multilineTextAlignment(.leading)
                .padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 36)
                .background(isOn ? Color.paperDeep : .clear, in: .rect(cornerRadius: 18))
                .frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
