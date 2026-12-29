import CoreText
import SwiftUI

/// Colours and type from the Ink and Agency design system.
extension Color {
    static let paper = ink(0xFAF6EF, dark: 0x1A1614)
    static let paperWarm = ink(0xF4ECDD, dark: 0x241C19)
    static let paperDeep = ink(0xEDE3CF, dark: 0x2A211C)
    static let paperEdge = ink(0xD8C9AD, dark: 0x3A2D26)
    static let ink = ink(0x1A1614, dark: 0xF4ECDD)
    static let inkSoft = ink(0x3A322C, dark: 0xDDD1BB)
    static let inkMute = ink(0x6B625A, dark: 0xA89E8F)
    /// Only for things that can be tapped.
    static let rose = ink(0xCB0162, dark: 0xE24A8A)
    static let onRose = ink(0xFAF6EF, dark: 0x1A1614)
    static let teal = ink(0x1A5B6E, dark: 0x5BA3B8)
    static let plum = ink(0x6B3A6E, dark: 0xB183B5)
    static let sepia = ink(0x8A5A3C, dark: 0xB8875F)
    static let ochre = ink(0x8A5C00, dark: 0xD9A13F)
    static let moss = ink(0x4D7C43, dark: 0x7FAE6A)
    static let printPaper = ink(0xFFFDF8, dark: 0xE9E0CF)

    private static func ink(_ light: UInt32, dark: UInt32) -> Color {
        func parts(_ hex: UInt32) -> (CGFloat, CGFloat, CGFloat) {
            (CGFloat(hex >> 16 & 0xFF) / 255, CGFloat(hex >> 8 & 0xFF) / 255, CGFloat(hex & 0xFF) / 255)
        }
        let (l, d) = (parts(light), parts(dark))
        #if canImport(UIKit)
        return Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: d.0, green: d.1, blue: d.2, alpha: 1) : UIColor(red: l.0, green: l.1, blue: l.2, alpha: 1) })
        #else
        return Color(NSColor(name: nil) { look in
            let c = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? d : l
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        })
        #endif
    }
}

/// Sizes grow with the reader's text setting.
extension Font {
    static let display = Font.custom("Fraunces", size: 36, relativeTo: .largeTitle)
    static let title = Font.custom("Fraunces", size: 30, relativeTo: .title)
    static let heading = Font.custom("Fraunces", size: 20, relativeTo: .title3).weight(.medium)
    static let text = Font.custom("Fraunces", size: 17, relativeTo: .body)
    static let small = Font.custom("Fraunces", size: 15, relativeTo: .subheadline)
    static let hand = Font.custom("Caveat", size: 23, relativeTo: .title3)
    static let count = Font.custom("JetBrains Mono", size: 12, relativeTo: .caption)

    static func registerAll() {
        let files = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        CTFontManagerRegisterFontURLs(files as CFArray, .process, true, nil)
    }
}

struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.text.weight(.medium))
            .foregroundStyle(Color.onRose)
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .background(Color.rose.opacity(configuration.isPressed ? 0.8 : isEnabled ? 1 : 0.4), in: .rect(cornerRadius: 4))
            .contentShape(.rect)
    }
}

struct TextButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.small.italic())
            .foregroundStyle(Color.rose.opacity(configuration.isPressed ? 0.6 : 1))
            .frame(minHeight: 44)
            .contentShape(.rect)
    }
}

extension ButtonStyle where Self == PrimaryButton { static var primary: PrimaryButton { .init() } }
extension ButtonStyle where Self == TextButton { static var quiet: TextButton { .init() } }

struct TagLabel: View {
    var text: String
    var tone: Color

    var body: some View {
        Text(text)
            .font(.small)
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(tone.opacity(0.22), in: .rect(cornerRadius: 6))
    }
}

struct Rule: View {
    var body: some View {
        Line().stroke(Color.ink.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 4])).frame(height: 1).accessibilityHidden(true)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: 0, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}
