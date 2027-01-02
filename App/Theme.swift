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
    static let indigo = ink(0x46508F, dark: 0x97A3DC)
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

/// A pill painted in one stroke, so its edge wanders a little. The same every time it's drawn.
struct InkStroke: Shape {
    func path(in rect: CGRect) -> Path {
        let reach: CGFloat = 4, inner = rect.insetBy(dx: reach, dy: reach)
        guard inner.width > 0, inner.height > 0 else { return Path(rect) }
        let radius = min(inner.width, inner.height) / 2
        let straight = inner.width - 2 * radius, curve = CGFloat.pi * radius, length = 2 * (straight + curve)
        let count = max(24, Int(length / 7))
        // Whole waves, so the ends of the line meet.
        let waves: [(length: CGFloat, height: CGFloat, start: CGFloat)] = [(236, 1.7, 0.4), (131, 1.3, 2.6), (47, 0.5, 4.1), (19, 0.2, 1.3)]
        let points = (0..<count).map { index -> CGPoint in
            let along = length * CGFloat(index) / CGFloat(count)
            let off = waves.reduce(0) { $0 + $1.height * sin(2 * .pi * (length / $1.length).rounded() * along / length + $1.start) }
            let out = radius + off
            switch along {
            case ..<straight: return CGPoint(x: inner.minX + radius + along, y: inner.midY - out)
            case ..<(straight + curve):
                let angle = (along - straight) / radius - .pi / 2
                return CGPoint(x: inner.maxX - radius + cos(angle) * out, y: inner.midY + sin(angle) * out)
            case ..<(2 * straight + curve): return CGPoint(x: inner.maxX - radius - (along - straight - curve), y: inner.midY + out)
            default:
                let angle = (along - 2 * straight - curve) / radius + .pi / 2
                return CGPoint(x: inner.minX + radius + cos(angle) * out, y: inner.midY + sin(angle) * out)
            }
        }
        func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        return Path { path in
            path.move(to: middle(points[count - 1], points[0]))
            for index in 0..<count { path.addQuadCurve(to: middle(points[index], points[(index + 1) % count]), control: points[index]) }
            path.closeSubpath()
        }
    }
}

struct PrimaryButton: ButtonStyle {
    /// As wide as it's allowed to be, for a phone.
    var isWide = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.text.weight(.medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.onRose)
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: 54)
            .background(Color.rose.opacity(configuration.isPressed ? 0.8 : isEnabled ? 1 : 0.4), in: InkStroke())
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

extension ButtonStyle where Self == PrimaryButton {
    static var primary: PrimaryButton { .init() }
    static var primaryWide: PrimaryButton { .init(isWide: true) }
}
extension ButtonStyle where Self == TextButton { static var quiet: TextButton { .init() } }

/// One of a few lists to look at, with how much is in it.
struct FilterPill: View {
    var name: String
    var count: Int
    var tone: Color?
    var isOn: Bool
    var show: () -> Void

    var body: some View {
        Button(action: show) {
            HStack(spacing: 7) {
                if let tone { Circle().fill(tone).frame(width: 9, height: 9) }
                Text(name).font(isOn ? .small.weight(.medium) : .small).foregroundStyle(isOn ? Color.ink : .inkSoft)
                Text(count.formatted()).font(.count).foregroundStyle(isOn ? Color.inkSoft : .inkMute)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(isOn ? Color.paperDeep : .clear, in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
