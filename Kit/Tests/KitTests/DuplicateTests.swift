import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Albums
@testable import PhotoReading
@testable import Sharing

private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

private func canvas(_ width: Int, _ height: Int, _ draw: (CGContext) -> Void) -> CGImage {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.interpolationQuality = .high
    draw(context)
    return context.makeImage()!
}

/// A made-up scene: a sky, some hills and a few shapes. Each seed gives another one.
private func scene(_ seed: UInt64, width: Int = 400, height: Int = 300, moved: Double = 0, light: Double = 1, color: Bool = true) -> CGImage {
    var state = seed &* 0x9E37_79B9_7F4A_7C15 | 1
    func next() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state % 1000) / 1000
    }
    func paint() -> CGColor {
        let (r, g, b) = (next() * light, next() * light, next() * light), gray = 0.299 * r + 0.587 * g + 0.114 * b
        return color ? CGColor(srgbRed: r, green: g, blue: b, alpha: 1) : CGColor(srgbRed: gray, green: gray, blue: gray, alpha: 1)
    }
    return canvas(width, height) { context in
        let (w, h) = (Double(width), Double(height))
        context.setFillColor(paint())
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for _ in 0..<14 {
            context.setFillColor(paint())
            context.fillEllipse(in: CGRect(x: (next() - 0.2 + moved) * w, y: (next() - 0.2) * h, width: (0.15 + next() * 0.4) * w, height: (0.15 + next() * 0.4) * h))
        }
    }
}

private func resaved(_ image: CGImage, width: Int, quality: Double = 0.6) -> CGImage {
    let small = canvas(width, width * image.height / image.width) { $0.draw(image, in: CGRect(x: 0, y: 0, width: width, height: width * image.height / image.width)) }
    let data = NSMutableData(), file = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(file, small, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    CGImageDestinationFinalize(file)
    return CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(data, nil)!, 0, nil)!
}

private func shot(_ id: String, _ image: CGImage, at seconds: TimeInterval, isText: Bool = false) throws -> Duplicates.Shot {
    Duplicates.Shot(id: id, date: start + seconds, width: image.width, height: image.height, isText: isText, look: try #require(Look(image)))
}

@Test func findsAPhotoThatWasSavedAgain() throws {
    let years: TimeInterval = 3 * 365 * 86_400
    var shots = try (1...40).map { try shot("other \($0)", scene(UInt64($0 + 100)), at: Double($0) * 5_000) }
    shots.append(try shot("whole", scene(1), at: 0))
    shots.append(try shot("sent", resaved(scene(1), width: 200), at: years))
    shots.append(try shot("tiny", resaved(scene(1), width: 64, quality: 0.4), at: years + 9_000))
    let found = Duplicates.find(in: shots)
    #expect(found.count == 1, "Only these three belong together")
    #expect(found.first?.photos == ["whole", "sent", "tiny"])
    #expect(found.first?.copies == [["whole", "sent", "tiny"]])
}

@Test func anEditedPhotoIsNotACopy() throws {
    let found = Duplicates.find(in: [
        try shot("color", scene(2), at: 0), try shot("mono", scene(2, color: false), at: 90_000), try shot("darker", scene(2, light: 0.6), at: 180_000),
    ])
    #expect(found.map(\.photos) == [["color", "mono", "darker"]])
    #expect(found.first?.copies == [], "Someone made these on purpose")
}

@Test func takesOfOneShotGoTogetherWithNothingMarked() throws {
    let takes = try [0, 0.02, 0.04].enumerated().map { try shot("take \($0.offset)", scene(3, moved: $0.element), at: Double($0.offset) * 4) }
    var found = Duplicates.find(in: takes + [try shot("next", scene(4), at: 12)])
    #expect(found.map(\.photos) == [["take 0", "take 1", "take 2"]], "What's in front of the camera next is another photo")
    #expect(found.first?.copies == [])
    found[0].mark(Dictionary(uniqueKeysWithValues: takes.map { ($0.id, .init(width: 400, height: 300)) }))
    #expect(found[0].extras.isEmpty)

    // The same shifts an hour apart are two visits.
    #expect(Duplicates.find(in: [try shot("a", scene(3), at: 0), try shot("b", scene(3, moved: 0.04), at: 3_600)]).isEmpty)
    // On a tripod nothing moves, so only the seconds between them say that these are two takes.
    #expect(Duplicates.find(in: [try shot("a", scene(3), at: 0), try shot("b", scene(3), at: 2)]).first?.copies == [])
    #expect(Duplicates.find(in: [try shot("a", scene(3), at: 0), try shot("b", scene(3), at: 0)]).first?.copies == [["a", "b"]], "Imported twice")
    #expect(Duplicates.find(in: [try shot("a", scene(3), at: 0), try shot("b", resaved(scene(3), width: 200), at: 2)]).first?.copies == [["a", "b"]], "Sent right after it was taken")
}

@Test func aSlowPanIsNotOneLongSet() throws {
    let pan = try (0..<12).map { try shot("pan \($0)", scene(5, moved: Double($0) * 0.05), at: Double($0) * 5) }
    let found = Duplicates.find(in: pan)
    #expect(found.allSatisfy { $0.photos.count <= 5 }, "\(found.map(\.photos))")
}

@Test func nothingToSeeMeansNothingToCompare() throws {
    let dark = canvas(400, 300) { $0.setFillColor(gray: 0.02, alpha: 1); $0.fill(CGRect(x: 0, y: 0, width: 400, height: 300)) }
    #expect(Duplicates.find(in: [try shot("pocket", dark, at: 0), try shot("bag", dark, at: 5)]).isEmpty)
    #expect(Duplicates.find(in: []).isEmpty)
    // Stretched to the same square they'd match, but one's a square and one isn't.
    #expect(Duplicates.find(in: [try shot("wide", scene(6), at: 0), try shot("square", scene(6, width: 300), at: 90_000)]).isEmpty)
}

/// A letter, or a chat, where only one word is different.
private func page(_ word: Int, width: Int = 600, height: Int = 800, bubbles: Bool = false) -> CGImage {
    canvas(width, height) { context in
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for line in 0..<12 {
            context.setFillColor(bubbles && line.isMultiple(of: 3) ? CGColor(srgbRed: 0.1, green: 0.5, blue: 1, alpha: 1) : CGColor(gray: 0.45, alpha: 1))
            context.fill(CGRect(x: 60, y: 60 + line * height / 14, width: width * (30 + line * 37 % 50) / 100 + (line == word ? 14 : 0), height: height / 50))
        }
    }
}

@Test func wordsAreNeverMarked() throws {
    let (big, day) = (Lookalikes.Facts(width: 4032, height: 3024), 86_400.0)
    func marked(_ one: CGImage, _ other: CGImage, isText: Bool = false) throws -> Lookalikes? {
        var set = try #require(Duplicates.find(in: [try shot("a", one, at: 0, isText: isText), try shot("b", other, at: day)]).first, "They should still be shown")
        set.mark(["a": big, "b": big])
        return set
    }
    #expect(try marked(page(3), page(4))?.extras == [], "A scanned letter")
    #expect(try marked(page(3, width: 590, height: 1280, bubbles: true), page(4, width: 590, height: 1280, bubbles: true))?.extras == [], "A chat someone sent, which Photos doesn't call a screenshot")
    #expect(try marked(scene(9), scene(9), isText: true)?.extras == [])
    #expect(try Duplicates.find(in: [shot("photo", scene(2), at: 0), shot("read as a drawing", scene(2, color: false), at: day, isText: true)]).count == 1, "One of them isn't text, so this is an edit")
    #expect(try marked(scene(9), scene(9))?.extras == ["b"])
}

@Test func picksTheOneToKeep() throws {
    typealias Facts = Lookalikes.Facts
    func marked(_ facts: [String: Facts]) -> Set<String> {
        var set = Lookalikes(photos: facts.keys.sorted(), copies: [facts.keys.sorted()], first: start, last: start)
        set.mark(facts)
        return set.extras
    }
    let (big, small) = (Facts(width: 4032, height: 3024), Facts(width: 1600, height: 1200))
    #expect(marked(["a": small, "b": big]) == ["a"], "The biggest stays")
    #expect(marked(["a": big, "b": big, "c": big]) == ["b", "c"], "With nothing between them, the first stays")
    #expect(marked(["a": .init(width: 3800, height: 2850), "b": big]) == ["a"], "Even when there's not much in it")
    #expect(marked(["a": .init(width: 3800, height: 2850, isLive: true, albums: ["Wedding"]), "b": big]) == ["a"], "And whatever else the small one has")
    #expect(marked(["a": .init(width: 4030, height: 3022), "b": big]) == ["a"])
    #expect(marked(["a": big, "b": .init(width: 1600, height: 1200, isFavorite: true)]) == [], "The big one always stays, and a favorite is never marked")
    #expect(marked(["a": big, "b": .init(width: 1600, height: 1200, isFavorite: true), "c": small]) == ["c"])
    #expect(marked(["a": big, "b": .init(width: 4032, height: 3024, isFavorite: true)]) == ["a"], "At the same size, the favorite stays")
    #expect(marked(["a": .init(width: 10, height: 10, isFavorite: true), "b": .init(width: 10, height: 10, isFavorite: true)]) == [])
    #expect(marked(["a": big, "b": .init(width: 4030, height: 3022, albums: ["Wedding"])]) == ["a"], "A few pixels don't beat an album")
    #expect(marked([:]) == [])
}

@Test func answersAboutDuplicatesStick() {
    func set(_ photos: [String]) -> Lookalikes { Lookalikes(photos: photos, copies: [photos], first: start, last: start) }
    func open(answered: Set<String>, setAside: Set<String>) -> [Lookalikes] { Duplicates.open(found, answered: answered, setAside: setAside, facts: [:]) }
    let found = [set(["a", "b", "c"])]
    #expect(open(answered: [], setAside: []) == found)
    #expect(open(answered: ["a", "b", "c"], setAside: []).isEmpty, "Kept them all")
    #expect(open(answered: ["a", "b", "c"], setAside: ["b"]).isEmpty)
    let back = open(answered: ["a", "b"], setAside: ["b"])
    #expect(back.map(\.photos) == [["a", "c"]], "A new copy asks again, without the one that's been set aside")
    #expect(back.first?.copies == [["a", "c"]])
}

@Test func oneAlwaysStays() {
    typealias Facts = Lookalikes.Facts
    let facts = ["big": Facts(width: 4032, height: 3024), "small": Facts(width: 1600, height: 1200), "tiny": Facts(width: 640, height: 480)]
    let all = Lookalikes(photos: ["big", "small", "tiny"], copies: [["big", "small", "tiny"]], first: start, last: start)
    // The owner kept the small one and set the big one aside. Then another copy turned up.
    let open = Duplicates.open([all], answered: ["big", "small"], setAside: ["big"], facts: facts)
    #expect(open.first?.extras == ["tiny"], "The big one is on its way out, so the small one has to stay")
    #expect(Duplicates.open([all], answered: [], setAside: ["big", "small"], facts: facts).isEmpty, "The last one isn't a duplicate")

    #expect(all.lettingGo(of: ["big"], facts) == ["big"])
    #expect(all.lettingGo(of: ["big", "small", "tiny"], facts) == ["small", "tiny"])
    #expect(open.first?.lettingGo(of: ["big", "small", "tiny"], facts) == ["tiny"], "Chosen when there was still another one")
    #expect(all.lettingGo(of: ["big", "small", "tiny"], [:]).count == 2, "Even when nothing's known about them")
}

@Test func selectingThemAllLeavesOne() {
    typealias Facts = Lookalikes.Facts
    let same = Facts(width: 4032, height: 3024), favorite = Facts(width: 4032, height: 3024, isFavorite: true)
    let takes = Lookalikes(photos: ["a", "b", "c"], copies: [], first: start, last: start)
    let alike = ["a": same, "b": same, "c": same]
    #expect(takes.lettingGoOfMost([], alike) == ["b", "c"], "With nothing between them, the first stays")
    #expect(takes.lettingGoOfMost(["a"], alike) == ["a", "c"], "Nothing that was chosen is taken back")
    #expect(takes.lettingGoOfMost(["a", "b"], alike) == ["a", "b"], "The owner already picked the one to keep")
    #expect(takes.lettingGoOfMost(["a", "b", "c"], alike) == ["b", "c"])
    #expect(takes.lettingGoOfMost([], ["a": same, "b": favorite, "c": same]) == ["a", "c"], "The favorite stays")
    #expect(takes.lettingGoOfMost([], ["a": same, "b": favorite, "c": favorite]) == ["a"], "So do two of them")
    #expect(takes.lettingGoOfMost(["b"], ["a": same, "b": favorite, "c": same]) == ["b", "c"], "Unless the owner chose one")
    #expect(takes.lettingGoOfMost([], ["a": same, "b": .init(width: 1600, height: 1200, isFavorite: true), "c": same]) == ["c"], "A small favorite stays, and so does a big one")
    #expect(takes.lettingGoOfMost([], [:]) == [], "It could be a favorite, for all it knows")
}

@Test func deletingOnlyTheAlbumBringsTheDuplicatesBack() {
    let said = Decision(proposal: Decision.extras, kind: .extras, title: "Extras", album: "album", offered: ["a", "b", "c", "d"], added: ["b"], date: start)
    #expect(said.withoutAlbum.offered == ["a", "c", "d"], "c and d were kept, and that still stands")
    #expect(said.withoutAlbum.album == nil && said.withoutAlbum.added.isEmpty)
    let trip = Decision(proposal: "trip", kind: .trip, title: "Maine", album: "album", offered: ["a", "b"], added: ["b"], date: start)
    #expect(trip.withoutAlbum.offered == ["a", "b"], "For any other album, deleting it means no")
}

@Test func devicesAgreeOnTheAlbumOfExtras() {
    func said(_ album: String?, _ offered: Set<String>, _ added: Set<String>, _ seconds: TimeInterval) -> Decision {
        Decision(proposal: Decision.extras, kind: .extras, title: "Extras", album: album, offered: offered, added: added, date: start + seconds)
    }
    let mac = said("album", ["a", "b"], ["b"], 0), phone = said(nil, ["c", "d"], [], 60)
    for merged in [Decision.merge([mac], into: [phone]), Decision.merge([phone], into: [mac])] {
        #expect(merged.count == 1)
        #expect(merged.first?.album == "album", "Or the next one would make a second album")
        #expect(merged.first?.added == ["b"])
        #expect(merged.first?.offered == ["a", "b", "c", "d"], "Both had answers, and neither should be asked again")
    }
    var undone = said(nil, [], [], 90)
    undone.isUndone = true
    #expect(Decision.merge([undone], into: [mac]).first?.album == nil)

    let parcel = Parcel(device: "mac", readings: [], decisions: [mac], cloud: ["album": "A", "a": "1", "b": "2"])
    #expect(parcel.version == 4, "An older app wouldn't know what this is")
    #expect(parcel.open(local: ["A": ["album"], "1": ["a"], "2": ["b"]]).decisions.first?.added == ["b"])
}

@Test func looksSurviveBeingSaved() throws {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = LookStore(folder: folder)
    #expect(store.load().isEmpty)
    let looks = ["a": SavedLook(look: try #require(Look(scene(7))), changed: start), "b": SavedLook(look: try #require(Look(scene(8))), changed: nil)]
    try store.save(looks)
    #expect(store.load() == looks)
    let file = try #require(FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first)
    #expect(try Data(contentsOf: file).count < 1_500, "It should stay a few hundred bytes a photo")
    try Data("not a list".utf8).write(to: file)
    #expect(store.load().isEmpty, "It starts over")
}
