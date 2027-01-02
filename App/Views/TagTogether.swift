import Albums
import SwiftUI

/// A photo on a page of them. A tap opens it, or picks it while photos are being picked.
struct PhotoButton: View {
    var id: String
    /// All of the page's, for stepping through them one by one.
    var line: [String]
    var points: CGFloat
    var shape: CGFloat = 1
    var corner: CGFloat = 4
    @Binding var picking: Picking
    /// Before it's opened.
    var leaving: () -> Void = {}
    @Environment(LibraryModel.self) private var library
    @Environment(Viewer.self) private var viewer

    var body: some View {
        let isPicked = picking.photos.contains(id)
        Button(action: tap) {
            AssetImage(id: id, points: points)
                .aspectRatio(shape, contentMode: .fit)
                .overlay { if picking.isOn { mark(isPicked) } }
                .clipShape(.rect(cornerRadius: corner))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if picking.isOn { Button("Look closer", systemImage: "tag") { viewer.open(id, among: line) } } else {
                Button("Select", systemImage: "checkmark.circle") { picking.start(with: id) }
            }
        }
        .accessibilityLabel(library.taken[id].map { "Photo from \($0.formatted(date: .long, time: .shortened))" } ?? "Photo")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private func tap() {
        #if os(macOS)
        let keys = NSEvent.modifierFlags
        if keys.contains(.shift) { return picking.reach(id, along: line) }
        if keys.contains(.command) { return picking.toggle(id) }
        #endif
        if picking.isOn { return picking.toggle(id) }
        leaving()
        viewer.open(id, among: line)
    }

    private func mark(_ isPicked: Bool) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Color.paper.opacity(isPicked ? 0.35 : 0)
            if isPicked { RoundedRectangle(cornerRadius: corner).strokeBorder(Color.ink, lineWidth: 3) }
            PickMark(isPicked: isPicked)
        }
    }
}

/// The circle in the corner of a photo that can be selected. It has to show on any photo, snow and night alike.
struct PickMark: View {
    var isPicked: Bool

    var body: some View {
        Circle().fill(isPicked ? Color.ink : .black.opacity(0.28))
            .overlay { Circle().strokeBorder(isPicked ? Color.paper : .white, lineWidth: 1.5) }
            .overlay { if isPicked { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.paper) } }
            .frame(width: 24, height: 24)
            .padding(8)
            .accessibilityHidden(true)
    }
}

extension View {
    /// What to do with the photos that are picked, at the bottom of their page. Afterwards it says what was done, with a way back.
    func picks(_ picking: Binding<Picking>, from line: [String], steps: Binding<[TagStep]>, margin: CGFloat, isTyping: Bool = false) -> some View {
        modifier(Picks(picking: picking, line: line, steps: steps, margin: margin, isTyping: isTyping))
    }
}

private struct Picks: ViewModifier {
    private struct Batch: Identifiable {
        let id = UUID()
        /// The ones that were picked when it was opened. Tagging them can take them off the page.
        var photos: [String]
    }

    @Binding var picking: Picking
    var line: [String]
    /// What's been done to their tags, the last one last.
    @Binding var steps: [TagStep]
    var margin: CGFloat
    /// There's a text box with the keyboard, and ⌘A is for its words.
    var isTyping: Bool
    @Environment(LibraryModel.self) private var library
    @Environment(Viewer.self) private var viewer
    @State private var batch: Batch?
    #if os(iOS)
    /// Not while a photo is open on top of it. That one wants the keyboard.
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.verticalSizeClass) private var height
    #endif

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if picking.isOn { bar { choice } } else if !steps.isEmpty { bar { TagNews(steps: $steps, close: "Done") { steps = [] } } }
            }
            .onChange(of: picking.isOn) {
                viewer.isPicking = picking.isOn
                if picking.isOn { steps = [] }
            }
            // Everything was deleted, and that goes for the names of tags on this bar too.
            .onChange(of: library.round) { steps = [] }
            .onChange(of: batch == nil) { if batch == nil, !steps.isEmpty { picking.stop() } }
            #if os(iOS)
            .hearsKeys(picking.isOn && batch == nil && isEnabled ? [.init("Cancel", UIKeyCommand.inputEscape) { picking.stop() }] : []) { picking.pickAll(line) }
            #endif
            .onAppear { viewer.isPicking = picking.isOn }
            .onDisappear { viewer.isPicking = false }
    }

    /// A phone on its side has no height to spare, and a Mac has the width.
    private var isRow: Bool {
        #if os(iOS)
        height == .compact
        #else
        true
        #endif
    }

    private var under: CGFloat {
        #if os(iOS)
        isRow ? 4 : 8
        #else
        10
        #endif
    }

    private func bar(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .frame(maxWidth: isRow ? 680 : 560)
            .padding(EdgeInsets(top: 10, leading: margin, bottom: under, trailing: margin))
            .frame(maxWidth: .infinity)
            .background(Color.paper.ignoresSafeArea())
            .overlay(alignment: .top) { Color.paperEdge.frame(height: 1) }
            .tint(.rose)
    }

    private var choice: some View {
        let count = picking.photos.count, isAll = count == line.count && count > 0
        let layout = isRow ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 2))
        return layout {
            Button(count == 0 ? "Tag photos" : "Tag \(count.formatted()) photo\(count == 1 ? "" : "s")") { batch = Batch(photos: line.filter(picking.photos.contains)) }
                #if os(iOS)
                .buttonStyle(.primaryWide)
                #else
                .buttonStyle(.primary)
                #endif
                .disabled(count == 0)
                .accessibilityIdentifier("tag picked")
                .chooser(item: $batch, edge: .top) { TagChooser(photos: $0.photos, steps: $steps) }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 28) { others(isAll) }
                VStack(spacing: 0) { others(isAll) }
            }
            .disabled(batch != nil)
        }
    }

    private func others(_ isAll: Bool) -> some View {
        Group {
            Button(isAll ? "Select none" : "Select all \(line.count.formatted())") { if isAll { picking.pickNone() } else { picking.pickAll(line) } }
                #if os(macOS)
                .keyboardShortcut(isAll || isTyping ? nil : .init("a"))
                #endif
                .accessibilityIdentifier("select all")
            Button("Cancel") { picking.stop() }
                #if os(macOS)
                .keyboardShortcut(.cancelAction)
                #endif
                .accessibilityIdentifier("stop selecting")
        }
        .buttonStyle(.quiet)
        .fixedSize()
    }
}

extension TagStep {
    var news: String {
        let tags = names.map { PhotoTags.Tag(name: $0).label }.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
        let photos = "\(count.formatted()) photo\(count == 1 ? "" : "s")"
        guard count > 0 else { return isIn ? "They all have \(tags) already." : "None of them have \(tags)." }
        return isIn ? "Put \(tags) on \(photos)." : "Took \(tags) off \(photos)."
    }
}

/// The last thing that was done to a lot of photos' tags. Undoing it brings up the one before.
private struct TagNews: View {
    @Binding var steps: [TagStep]
    var close: String?
    var done: () -> Void = {}
    @Environment(LibraryModel.self) private var library
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var isWorking = false

    var body: some View {
        if let step = steps.last {
            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 20))
            layout {
                Text(step.news).foregroundStyle(Color.inkSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("tag news")
                HStack(spacing: 20) {
                    Button("Undo") { undo(step) }.disabled(isWorking).accessibilityIdentifier("undo tags")
                    if let close { Button(close, action: done).accessibilityIdentifier("close news") }
                }
                .buttonStyle(.quiet).fixedSize()
            }
        }
    }

    private func undo(_ step: TagStep) {
        isWorking = true
        Task {
            await library.undo(step)
            if steps.last == step { steps.removeLast() }
            isWorking = false
        }
    }
}

/// Adds tags to all the photos that were picked, and takes them off.
private struct TagChooser: View {
    var photos: [String]
    @Binding var steps: [TagStep]
    @Environment(LibraryModel.self) private var library
    @State private var tags: ManyTags?
    @State private var own: [String] = []
    @State private var typed = ""
    /// Something that was typed and changed nothing.
    @State private var idle: TagStep?
    /// One after the other, so nothing that's typed quickly gets lost.
    @State private var work: Task<Void, Never>?
    @State private var showsEvery = false
    @FocusState private var isFocused: Bool
    /// More than this on only some of them is mostly noise.
    private let most = 12

    var body: some View {
        Chooser(title: "Tag \(photos.count.formatted()) photo\(photos.count == 1 ? "" : "s")", hasField: true, share: 0.66, height: 540) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    TagEntry(typed: $typed, isFocused: $isFocused, own: offered) { set($0, isIn: true, isTyped: true) }
                    if let idle { Text(idle.news).foregroundStyle(Color.inkSoft).accessibilityIdentifier("tag news") } else { TagNews(steps: $steps) }
                    if let tags {
                        if !tags.onAll.isEmpty {
                            part(photos.count == 1 ? "On it now" : "On all of them") { ForEach(tags.onAll) { share in TagChip(tag: share.tag) { set([share.tag.name], isIn: false) } } }
                        }
                        if !tags.onSome.isEmpty {
                            part("On some of them", "\(tap) one to put it on the rest.") {
                                ForEach(showsEvery ? tags.onSome : Array(tags.onSome.prefix(most))) { share in
                                    TagChip(tag: share.tag, count: share.count, hint: "Puts it on the rest") { set([share.tag.name], isIn: true) } takeOff: { set([share.tag.name], isIn: false) }
                                }
                            }
                            if tags.onSome.count > most, !showsEvery { Button("Show \((tags.onSome.count - most).formatted()) more") { showsEvery = true }.buttonStyle(.quiet).padding(.top, -12).accessibilityIdentifier("more tags") }
                        }
                    }
                    Text("Tags stay in this app. The photos themselves aren't changed.").font(.small).foregroundStyle(Color.inkMute)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 4, leading: 20, bottom: 24, trailing: 20))
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .problemAlert()
        .task(id: library.tagRound) {
            let new = await library.tags(onAnyOf: photos), names = await library.ownTags()
            if !Task.isCancelled { (tags, own) = (new, names) }
        }
    }

    #if os(macOS)
    private let tap = "Click"
    #else
    private let tap = "Tap"
    #endif

    /// Once a tag is on some of them it's listed further down, so it isn't here too unless it's being typed.
    private var offered: [String] {
        guard let tags else { return [] }
        return own.filter { name in !tags.areAll(name) && (!typed.isEmpty || !tags.areSome(name)) }
    }

    private func part(_ title: String, _ note: String? = nil, @ViewBuilder _ chips: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.heading).accessibilityAddTraits(.isHeader)
                if let note { Text(note).font(.small).foregroundStyle(Color.inkMute) }
            }
            Flow(spacing: 8) { chips() }
        }
    }

    private func set(_ names: [String], isIn: Bool, isTyped: Bool = false) {
        let before = work
        work = Task {
            await before?.value
            guard let step = await library.setTags(names, isIn: isIn, on: photos) else { return }
            idle = step.count == 0 && isTyped ? step : nil
            if step.count > 0 { steps.append(step) }
        }
    }
}
