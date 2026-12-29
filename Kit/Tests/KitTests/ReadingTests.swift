import CoreGraphics
import Foundation
import Testing

@testable import PhotoReading

private func reading(
    _ activities: [Activity] = [], subject: PhotoReading.Subject = .people, scene: PlaceKind = .beach,
    occasion: Occasion = .none, things: [String] = []
) -> PhotoReading {
    PhotoReading(caption: "A test", kind: .photo, subject: subject, activities: activities, scene: scene, occasion: occasion, things: things)
}

@Test func tidyingDropsRepeatsAndNothingFits() {
    let tidy = reading([.none, .celebrating, .hiking, .hiking], scene: .forest, things: ["Dog", "dog", ""]).tidied()
    #expect(tidy.activities == [.hiking])
    #expect(tidy.tags == ["hiking", "forest", "dog"])
    #expect(reading([.none], scene: .other).tidied().tags.isEmpty)
    #expect(reading(occasion: .christmas).tags == ["beach", "christmas"])
}

@Test func emptyScenesHaveNoActivity() {
    #expect(reading([.driving], subject: .nobody).tidied().activities.isEmpty)
    #expect(reading([.running], subject: .animals).tidied().activities == [.running])
}

@Test func bothModelsMustAgree() {
    let (kept, dropped) = ActivityChecker.agree([.swimming, .playing], [.swimming: 0.7, .playing: 0.1, .reading: 0.2])
    #expect(kept == [.swimming] && dropped == [.playing])
    #expect(ActivityChecker.agree([.camping], [:]).kept.isEmpty)
}

@Test func sharesAddUpToOne() {
    let shares = ActivityChecker.shares([100, 100, 0])
    #expect(abs(shares.reduce(0, +) - 1) < 1e-9 && abs(shares[0] - 0.5) < 1e-9)
    #expect(ActivityChecker.shares([]).isEmpty)
}

@Test func secondModelLoadsAndKnowsEveryActivity() async throws {
    let checker = try await ActivityChecker()
    let named = Set(checker.phrases.phrases.compactMap(\.activity))
    // The two left out are never shown as tags.
    #expect(named == Set(Activity.allCases.map(\.rawValue)).subtracting(["none", "celebrating"]))

    let context = try #require(CGContext(
        data: nil, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(gray: 0.5, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
    let seen = try await checker.activities(in: #require(context.makeImage()))
    #expect(seen.count == named.count && seen.values.allSatisfy { (0...1).contains($0) })
}
