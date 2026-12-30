import SwiftUI

struct StartView: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        WashPage(showsPrints: true) {
            Text("Photeligence").font(.heading).foregroundStyle(Color.inkMute)
            Text("Your photos, sorted by \(Text("what's in them").italic())").font(.display)
            Text("Your own devices read the photos. You approve each album before it goes into Photos.").foregroundStyle(Color.inkSoft)
            Text("It needs full access. Apps with limited access can't create albums.").foregroundStyle(Color.inkSoft)
        } action: {
            VStack(spacing: 6) {
                Button("Allow full access") { Task { await library.askForAccess() } }
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("allow")
                PrivacyLink("Read the privacy policy")
            }
        }
    }
}

struct AccessView: View {
    var limited: Bool
    @Environment(LibraryModel.self) private var library
    @Environment(\.openURL) private var openURL
    /// Settings can't be reached from here, and turning access off doesn't delete what was read before.
    @State private var hasNotes = false

    var body: some View {
        WashPage {
            Text(limited ? "I can only see some of your photos" : "I can't see your photos").font(.display)
            Text(limited
                ? "With limited access, apps can't create albums. Choose full access in Settings, then come back."
                : "Turn on full access to Photos in Settings, then come back. Nothing goes into Photos until you approve it.")
                .foregroundStyle(Color.inkSoft)
        } action: {
            VStack(alignment: .leading, spacing: 28) {
                VStack(spacing: 6) {
                    Button("Open Settings") { openURL(Self.settings) }.buttonStyle(.primary)
                    HelpLink()
                }
                if hasNotes { DeleteEverything() }
            }
        }
        .onAppear { hasNotes = library.hasNotes }
    }

    #if os(iOS)
    static let settings = URL(string: UIApplication.openSettingsURLString)!
    #else
    static let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!
    #endif
}

/// Pages on the docs site, opened in the browser. Apps that are already out open these addresses, so the pages have to stay where they are.
enum Site {
    static let privacy = URL(string: "https://risadams.github.io/photeligence/privacy")!
    /// Common problems, then how to write to us.
    static let help = URL(string: "https://risadams.github.io/photeligence/trouble")!
}

struct PrivacyLink: View {
    var title: String

    init(_ title: String = "Privacy policy") { self.title = title }

    var body: some View { Link(title, destination: Site.privacy).buttonStyle(.quiet).accessibilityIdentifier("privacy policy") }
}

struct HelpLink: View {
    var body: some View { Link("Get help", destination: Site.help).buttonStyle(.quiet).accessibilityIdentifier("get help") }
}

struct UnsupportedView: View {
    var body: some View {
        WashPage {
            Text("sorry about this").font(.hand).foregroundStyle(Color.teal)
            Text("This device can't run it").font(.display)
            Text("Photeligence needs Apple's built-in model. Albums you approve on a newer device will still show up here, in Photos.")
                .foregroundStyle(Color.inkSoft)
        } action: {
            HelpLink()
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
                    // Without this, a paragraph can lose its last line when several share the page.
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(24)
                    .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: alignment)
            }
        }
    }
}
