import Albums
import SwiftUI

/// A tag, with a way to take it off.
struct TagChip: View {
    var tag: PhotoTags.Tag
    /// How many of the photos have it, when that isn't all of them. A tap puts it on the rest.
    var count: Int?
    var hint = ""
    /// Nil where tapping it does nothing.
    var tap: (() -> Void)?
    var takeOff: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            if let tap {
                Button(action: tap) { words.frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.plain)
                    .accessibilityLabel(count.map { "\(tag.label), on \($0.formatted())" } ?? tag.label).accessibilityHint(hint).accessibilityIdentifier(count == nil ? "tag" : "some tag")
            } else {
                words.frame(minHeight: 44).accessibilityElement(children: .ignore).accessibilityLabel(tag.label).accessibilityIdentifier("tag")
            }
            Button("Take off", systemImage: "xmark", action: takeOff)
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.rose)
                .frame(width: 32, height: 44).contentShape(.rect)
                .accessibilityLabel("Take off \(tag.label)").accessibilityIdentifier("take off")
        }
        .padding(.leading, 14)
        .padding(.vertical, -3)
        .background(count == nil ? Color.paperWarm : .clear, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.paperEdge, lineWidth: 1) }
        .accessibilityElement(children: .contain)
    }

    private var words: some View {
        HStack(spacing: 7) {
            if count != nil { Image(systemName: "plus").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.rose) }
            if tag.isOwn { Image(systemName: "pencil").font(.system(size: 11)).foregroundStyle(Color.inkMute) }
            Text(tag.label).font(.small).multilineTextAlignment(.leading)
            if let count { Text(count.formatted()).font(.count).foregroundStyle(Color.inkMute) }
        }
    }
}

/// Where tags are typed, with the owner's own from before a tap away.
struct TagEntry: View {
    @Binding var typed: String
    var isFocused: FocusState<Bool>.Binding
    /// The ones that could still be added.
    var own: [String]
    var add: ([String]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                TextField("Add a tag", text: $typed, prompt: Text("Add a tag").foregroundStyle(Color.inkMute))
                    .textFieldStyle(.plain).labelsHidden().focused(isFocused).submitLabel(.done).onSubmit { take(typed) }
                    #if os(iOS)
                    // A capital makes it a name, so that's up to whoever's typing.
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    #endif
                    .accessibilityIdentifier("new tag")
                if !TagChanges.read(typed).isEmpty { Button("Add") { take(typed) }.buttonStyle(.quiet).accessibilityIdentifier("add tag") }
            }
            .frame(minHeight: 44)
            .overlay(alignment: .bottom) { Color.inkMute.frame(height: 1) }
            let offered = own.filter { typed.isEmpty || $0.localizedStandardContains(typed.trimmingCharacters(in: .whitespaces)) }.prefix(6)
            if !offered.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Yours from before").font(.small).foregroundStyle(Color.inkMute)
                    Flow(spacing: 14, lines: 0) {
                        ForEach(offered, id: \.self) { name in
                            Button { take(name) } label: { HStack(spacing: 5) { Image(systemName: "plus").font(.system(size: 10, weight: .semibold)); Text(name) } }
                                .buttonStyle(.quiet).accessibilityLabel("Add \(name)").accessibilityIdentifier("own tag")
                        }
                    }
                }
            }
        }
    }

    private func take(_ text: String) {
        let names = TagChanges.read(text)
        typed = ""
        guard !names.isEmpty else { return }
        add(names)
        // For the next one. Nothing typed means they're done.
        if isFocused.wrappedValue { Task { isFocused.wrappedValue = true } }
    }
}
