import CoreGraphics
import Foundation
import ImageIO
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

    // A painting of a bicycle, made for this project. The numbers have to mean something, not only be there:
    // in the simulator the graphics processor once answered every photo with zeros.
    let file = try #require(Bundle.module.url(forResource: "bicycle", withExtension: "jpg"))
    let source = try #require(CGImageSourceCreateWithURL(file as CFURL, nil))
    let seen = try await checker.activities(in: #require(CGImageSourceCreateImageAtIndex(source, 0, nil)))
    #expect(seen.count == named.count)
    #expect(try #require(seen[.cycling]) > 0.5 && seen.filter { $0.key != .cycling }.allSatisfy { $0.value < 0.1 })
}

@Test func anEmptyAnswerFromTheSecondModelIsNotUsed() {
    #expect(!ActivityChecker.isUsable([]))
    #expect(!ActivityChecker.isUsable(Array(repeating: 0, count: 768)))
    #expect(!ActivityChecker.isUsable([.nan, 1]))
    #expect(ActivityChecker.isUsable([0.6, 0.8]))
}
