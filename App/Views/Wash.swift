import SwiftUI

/// The rose and teal wash from the icon. It's for the first screen and the moment an album is made.
/// Albums and lists stay on plain paper, so nothing competes with the photos.
struct WashPage<Content: View, Action: View>: View {
    /// Painted prints on the wash. They're drawings, because the owner's photos can't be seen yet.
    var showsPrints = false
    @ViewBuilder var content: Content
    @ViewBuilder var action: Action

    var body: some View {
        GeometryReader { space in
            let isShort = space.size.height < 520
            let isWide = space.size.width >= 600
            let sides = max(space.safeAreaInsets.leading, space.safeAreaInsets.trailing)
            let wash: CGFloat = isShort ? 150 : showsPrints ? min(420, space.size.height * 0.46) : 250
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear
                        .overlay(alignment: .bottom) { Image(.washTop).resizable().scaledToFill() }
                        .clipped()
                        .overlay(alignment: .bottom) { if showsPrints, !isShort { prints.scaleEffect(isWide ? 1.35 : 1).padding(.bottom, wash * 0.2) } }
                        .frame(height: wash)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 14) {
                        content
                        // Within a thumb's reach on a phone, right after the text on anything bigger.
                        if isWide { action.padding(.top, 12) } else {
                            Spacer(minLength: 10)
                            action.frame(maxWidth: .infinity)
                        }
                    }
                    .frame(maxWidth: 520, alignment: .leading)
                    .padding(EdgeInsets(top: 12, leading: 24 + sides, bottom: 24, trailing: 24 + sides))
                }
                .frame(maxWidth: .infinity, minHeight: space.size.height + space.safeAreaInsets.top, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .ignoresSafeArea(edges: [.top, .horizontal])
        }
    }

    private var prints: some View {
        ZStack {
            Print(tilt: 11) { Image(.paintedRoad).resizable() }.frame(width: 136).offset(x: 116, y: -26)
            Print(tilt: -12) { Image(.paintedDog).resizable() }.frame(width: 136).offset(x: -116, y: -30)
            Print(tilt: -2) { Image(.paintedCoast).resizable() }.frame(width: 196)
        }
    }
}

/// A photo with a paper border, like one from a shop.
struct Print<Picture: View>: View {
    var tilt: Double
    @ViewBuilder var picture: Picture

    var body: some View {
        picture
            .aspectRatio(4 / 3, contentMode: .fit)
            .padding(8)
            .background(Color.printPaper)
            .overlay { Rectangle().stroke(Color.ink.opacity(0.12), lineWidth: 0.5) }
            .rotationEffect(.degrees(tilt))
    }
}

/// Three photos from an album that was just made, on a patch of wash that starts out pale and inks in.
struct InkedPrints: View {
    var ids: [String]
    var width: CGFloat = 360
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isInked = false

    private var shown: [String] {
        ids.count > 3 ? [ids[ids.count / 2], ids[0], ids[ids.count - 1]] : ids
    }

    var body: some View {
        Image(.washPatch).resizable().scaledToFit()
            .opacity(isInked || reduceMotion ? 1 : 0.16)
            .overlay {
                GeometryReader { space in
                    let width = space.size.width
                    ForEach(Array(shown.enumerated()), id: \.element) { index, id in
                        Print(tilt: [0.6, -1.4, 1.2][index]) { AssetImage(id: id, points: max(200, self.width * 0.45)) }
                            .frame(width: width * 0.4)
                            .position(spot(index, in: space.size))
                    }
                }
            }
            .frame(maxWidth: width)
            .accessibilityHidden(true)
            .onAppear { withAnimation(.easeInOut(duration: 1.2).delay(0.25)) { isInked = true } }
    }

    private func spot(_ index: Int, in size: CGSize) -> CGPoint {
        let spots: [CGPoint] = switch shown.count {
        case 1: [.init(x: 0.5, y: 0.5)]
        case 2: [.init(x: 0.3, y: 0.4), .init(x: 0.7, y: 0.6)]
        default: [.init(x: 0.5, y: 0.7), .init(x: 0.28, y: 0.3), .init(x: 0.72, y: 0.31)]
        }
        return CGPoint(x: spots[index].x * size.width, y: spots[index].y * size.height)
    }
}
