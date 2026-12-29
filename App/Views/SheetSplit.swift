#if os(macOS)
import SwiftUI

/// A list beside what's open, on one sheet of paper that runs up under the window's buttons.
/// The system's split view puts its list on glass, in a colour of its own, which clashes with the paper.
struct SheetSplit<List: View, Detail: View>: View {
    @ViewBuilder var list: List
    @ViewBuilder var detail: Detail
    @AppStorage("listHidden") private var isHidden = false

    /// The strip that holds the window's buttons, and the height they're centred in.
    private let strip: CGFloat = 40
    private let buttons: CGFloat = 32

    var body: some View {
        HStack(spacing: 0) {
            if !isHidden {
                list
                    .padding(.top, strip)
                    .frame(width: 340)
                    .background(Color.paper)
                Color.paperEdge.frame(width: 1)
            }
            detail.padding(.top, strip)
        }
        .overlay(alignment: .topLeading) {
            Button { isHidden.toggle() } label: {
                Image(systemName: "sidebar.leading").font(.system(size: 15)).foregroundStyle(Color.inkMute).frame(width: 40, height: buttons).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("s", modifiers: [.command, .control])
            .help(isHidden ? "Show the list" : "Hide the list")
            .accessibilityLabel(isHidden ? "Show the list" : "Hide the list")
            // Just right of the window's buttons.
            .padding(.leading, 76)
        }
        .ignoresSafeArea(edges: .top)
        .background(Color.paper.ignoresSafeArea())
    }
}
#endif
