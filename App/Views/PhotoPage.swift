import Albums
import SwiftUI

/// Opens a photo on a page of its own, or a search, from wherever in the window that's wanted. One per window.
@MainActor @Observable
final class Viewer {
    struct Look: Hashable, Identifiable {
        var photo: String
        /// The ones beside it, in the order they were shown.
        var line: [String]
        let id = UUID()

        static func == (one: Look, other: Look) -> Bool { one.id == other.id && one.photo == other.photo }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    struct Search: Equatable {
        /// Nil to start a new one.
        var search: WishDesk.Search?
        let id = UUID()
    }

    private(set) var look: Look?
    private(set) var search: Search?

    func open(_ photo: String, among line: [String]) { look = Look(photo: photo, line: line.contains(photo) ? line : [photo]) }
    func find(_ search: WishDesk.Search? = nil) { self.search = Search(search: search) }
}

extension View {
    /// Holding a photo, or right-clicking it, where a tap already does something else.
    func looksCloser(_ photo: String, among line: [String]) -> some View { modifier(LooksCloser(photo: photo, line: line)) }
}

private struct LooksCloser: ViewModifier {
    var photo: String
    var line: [String]
    @Environment(Viewer.self) private var viewer

    func body(content: Content) -> some View {
        content.contextMenu { Button("Look closer", systemImage: "tag") { viewer.open(photo, among: line) } }
    }
}

/// One photo, with what the app makes of it and what its owner says.
struct PhotoPage: View {
    @Binding var photo: String
    var line: [String]
    var margin: CGFloat = 40
    /// Whether a tag is being typed. The arrow keys belong to the field then.
    @Binding var isWriting: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        GeometryReader { space in
            let size = space.size
            // Whatever the keyboard covers still counts. An iPad's covers nearly everything for a moment as it changes shape,
            // and switching sides then would throw away the box that's being typed in.
            let height = size.height + space.safeAreaInsets.bottom
            // Side by side where there's room, which a phone on its side has too.
            if size.width >= 780 || size.width > height * 1.4 {
                HStack(alignment: .top, spacing: 0) {
                    picture(CGSize(width: size.width * 0.64, height: size.height), corner: 10, anchor: .top).padding(EdgeInsets(top: 8, leading: margin, bottom: margin / 2, trailing: 0)).frame(width: size.width * 0.64)
                    ScrollView { words.padding(EdgeInsets(top: 4, leading: margin * 0.8, bottom: 40, trailing: margin)) }.scrollDismissesKeyboard(.interactively)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        picture(size).frame(height: max(180, size.height * (textSize.isAccessibilitySize ? 0.4 : 0.46)))
                        words.padding(.horizontal, margin)
                    }
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .tint(.rose)
    }

    private var words: some View { PhotoWords(photo: photo, isWriting: $isWriting).id(photo).frame(maxWidth: 560, alignment: .leading) }

    @ViewBuilder private func picture(_ size: CGSize, corner: CGFloat = 0, anchor: Alignment = .center) -> some View {
        #if os(iOS)
        // Swiping goes along the line, one photo at a time.
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(line, id: \.self) { id in
                    AssetImage(id: id, points: max(size.width, size.height), isWhole: true, corner: corner, anchor: anchor).containerRelativeFrame(.horizontal)
                        .accessibilityElement().accessibilityHidden(false).accessibilityAddTraits(.isImage).accessibilityLabel("Photo").accessibilityIdentifier("whole photo")
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: Binding { photo } set: { if let new = $0 { photo = new } })
        #else
        AssetImage(id: photo, points: max(size.width, size.height), isWhole: true, corner: corner, anchor: anchor)
        #endif
    }
}

private struct PhotoWords: View {
    var photo: String
    @Binding var isWriting: Bool
    @Environment(LibraryModel.self) private var library
    @Environment(Viewer.self) private var viewer
    @State private var people: [String] = []
    @State private var own: [String] = []
    @State private var typed = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        let tags = library.tags(on: photo), state = library.state(of: photo)
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 2) {
                if let date = library.taken[photo] { Text(date.formatted(date: .long, time: .omitted)).font(.title).accessibilityAddTraits(.isHeader).accessibilityIdentifier("photo date") }
                Text([library.taken[photo]?.formatted(date: .omitted, time: .shortened), library.places[photo]?.title].compactMap(\.self).joined(separator: ", "))
                    .font(.small).foregroundStyle(Color.inkMute)
                if !people.isEmpty {
                    Text("With \(people.formatted(.list(type: .and).locale(Locale(identifier: "en_US"))))").foregroundStyle(Color.inkSoft).padding(.top, 4)
                }
            }
            if let sentence = tags.sentence {
                VStack(alignment: .leading, spacing: 0) {
                    Text("what I see").font(.hand).foregroundStyle(Color.teal)
                    Text(sentence).foregroundStyle(Color.inkSoft).textSelection(.enabled).accessibilityIdentifier("sentence")
                    Button("That's wrong") { library.setSentence(isIn: false, on: photo) }.buttonStyle(.quiet).accessibilityIdentifier("wrong sentence")
                }
            } else if tags.hasNoSentence {
                VStack(alignment: .leading, spacing: 0) {
                    Text("I've dropped what I wrote about this one.").foregroundStyle(Color.inkSoft)
                    Button("Bring it back") { library.setSentence(isIn: true, on: photo) }.buttonStyle(.quiet).accessibilityIdentifier("sentence back")
                }
            } else if state != .read {
                Text(state == .refused ? "Apple's model wouldn't read this one, so its tags are up to you." : "I haven't read this one yet. You can still tag it.")
                    .foregroundStyle(Color.inkSoft).accessibilityIdentifier("not read")
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Tags").font(.heading).accessibilityAddTraits(.isHeader)
                if tags.tags.isEmpty { Text("None yet.").foregroundStyle(Color.inkMute) } else {
                    Flow(spacing: 8) { ForEach(tags.tags) { tag in chip(tag) } }
                }
                field.padding(.top, 4)
                let offered = own.filter { name in !tags.has(name) && (typed.isEmpty || name.localizedStandardContains(typed.trimmingCharacters(in: .whitespaces))) }.prefix(6)
                if !offered.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Yours from before").font(.small).foregroundStyle(Color.inkMute)
                        Flow(spacing: 14, lines: 0) {
                            ForEach(offered, id: \.self) { name in
                                Button { add(name) } label: { HStack(spacing: 5) { Image(systemName: "plus").font(.system(size: 10, weight: .semibold)); Text(name) } }
                                    .buttonStyle(.quiet).accessibilityLabel("Add \(name)").accessibilityIdentifier("own tag")
                            }
                        }
                    }
                }
            }
            if !tags.takenOff.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Taken off").font(.small).foregroundStyle(Color.inkMute)
                    Flow(spacing: 14, lines: 0) {
                        ForEach(tags.takenOff) { tag in
                            Button { library.setTag(tag.name, isIn: true, on: photo) } label: {
                                HStack(spacing: 6) { Image(systemName: "arrow.uturn.backward").font(.system(size: 10, weight: .semibold)); Text(tag.label).strikethrough() }
                            }
                            .buttonStyle(.quiet).accessibilityLabel("Put \(tag.label) back").accessibilityIdentifier("put back")
                        }
                    }
                }
            }
            Text("Tags stay in this app. The photo itself isn't changed.").font(.small).foregroundStyle(Color.inkMute)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: library.tagRound) { own = library.ownTags }
        .task { people = library.people(in: photo) }
        .onChange(of: isFocused) { isWriting = isFocused }
        .onDisappear { if isFocused { isWriting = false } }
    }

    private var field: some View {
        HStack(spacing: 12) {
            TextField("Add a tag", text: $typed, prompt: Text("Add a tag").foregroundStyle(Color.inkMute))
                .textFieldStyle(.plain).labelsHidden().focused($isFocused).submitLabel(.done).onSubmit { add(typed) }
                #if os(iOS)
                // A capital makes it a name, so that's up to whoever's typing.
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                #endif
                .accessibilityIdentifier("new tag")
            if !TagChanges.read(typed).isEmpty { Button("Add") { add(typed) }.buttonStyle(.quiet).accessibilityIdentifier("add tag") }
        }
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
    }

    private func add(_ text: String) {
        let names = TagChanges.read(text)
        for name in names { library.setTag(name, isIn: true, on: photo) }
        typed = ""
        // For the next one. Nothing typed means they're done.
        if !names.isEmpty, isFocused { Task { isFocused = true } }
    }

    private func chip(_ tag: PhotoTags.Tag) -> some View {
        HStack(spacing: 4) {
            Button { viewer.find(tag.isOwn ? .tag(tag.name) : .words(tag.label)) } label: {
                HStack(spacing: 7) {
                    if tag.isOwn { Image(systemName: "pencil").font(.system(size: 11)).foregroundStyle(Color.inkMute) }
                    Text(tag.label).font(.small).multilineTextAlignment(.leading)
                }
                .frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel(tag.label).accessibilityHint("Finds the others").accessibilityIdentifier("tag")
            Button("Take off", systemImage: "xmark") { library.setTag(tag.name, isIn: false, on: photo) }
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.rose)
                .frame(width: 32, height: 44).contentShape(.rect)
                .accessibilityLabel("Take off \(tag.label)").accessibilityIdentifier("take off")
        }
        .padding(.leading, 14)
        .padding(.vertical, -3)
        .background(Color.paperWarm, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.paperEdge, lineWidth: 1) }
        .accessibilityElement(children: .contain)
    }
}
