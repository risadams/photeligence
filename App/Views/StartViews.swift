import SwiftUI

struct StartView: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        Page {
            Text("Your photos, sorted by \(Text("what's in them").italic().foregroundStyle(Color.rose))").font(.display)
            VStack(alignment: .leading, spacing: 0) {
                point("Your own devices read the photos, using Apple's built-in model. No account, no API key.")
                point("Place names are looked up on the device, without a map service.")
                point("You approve each album before it goes into Photos.")
                point("It needs full access. Apps with limited access can't create albums.", last: true)
            }
            Button("Allow full access") { Task { await library.askForAccess() } }
                .buttonStyle(.primary)
                .accessibilityIdentifier("allow")
        }
    }

    private func point(_ text: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            Text(text).foregroundStyle(Color.inkSoft).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 11)
            if !last { Rule() }
        }
    }
}

struct AccessView: View {
    var limited: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        Page {
            Text(limited ? "I can only see some of your photos" : "I can't see your photos").font(.display)
            Text(limited
                ? "With limited access, apps can't create albums. Choose full access in Settings, then come back."
                : "Turn on full access to Photos in Settings, then come back. Nothing goes into Photos until you approve it.")
                .foregroundStyle(Color.inkSoft)
            Button("Open Settings") { openURL(Self.settings) }.buttonStyle(.primary)
        }
    }

    #if os(iOS)
    static let settings = URL(string: UIApplication.openSettingsURLString)!
    #else
    static let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!
    #endif
}

struct UnsupportedView: View {
    var body: some View {
        Page {
            Text("sorry about this").font(.hand).foregroundStyle(Color.teal)
            Text("This device can't run it").font(.display)
            Text("Photeligence needs Apple's built-in model. Albums you approve on a newer device will still show up here, in Photos.")
                .foregroundStyle(Color.inkSoft)
        }
    }
}

/// One column of text, centred on big screens and scrolling when the text is large.
struct Page<Content: View>: View {
    /// Short messages sit in the middle. Anything that grows as it's used starts at the top.
    var alignment = Alignment.center
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { space in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) { content }
                    .frame(maxWidth: 520, alignment: .leading)
                    .padding(24)
                    .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: alignment)
            }
        }
    }
}
