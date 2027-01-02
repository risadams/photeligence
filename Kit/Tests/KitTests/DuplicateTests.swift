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
/// - Parameter guest: Someone small who walked into it, in the lower left.
private func scene(_ seed: UInt64, width: Int = 400, height: Int = 300, moved: Double = 0, light: Double = 1, isWarm: Bool = false, guest: Bool = false) -> CGImage {
    var state = seed &* 0x9E37_79B9_7F4A_7C15 | 1
    func next() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state % 1000) / 1000
    }
    func paint() -> CGColor {
        let (r, g, b) = (next() * light, next() * light, next() * light)
        return CGColor(srgbRed: r, green: isWarm ? g * 0.95 : g, blue: isWarm ? b * 0.75 : b, alpha: 1)
    }
    return canvas(width, height) { context in
        let (w, h) = (Double(width), Double(height))
        context.setFillColor(paint())
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for _ in 0..<14 {
            context.setFillColor(paint())
            context.fillEllipse(in: CGRect(x: (next() - 0.2 + moved) * w, y: (next() - 0.2) * h, width: (0.15 + next() * 0.4) * w, height: (0.15 + next() * 0.4) * h))
        }
        if guest {
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.fillEllipse(in: CGRect(x: 0.2 * w, y: 0.15 * h, width: 0.04 * w, height: 0.07 * h))
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fillEllipse(in: CGRect(x: 0.2 * w, y: 0.22 * h, width: 0.04 * w, height: 0.05 * h))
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

private struct Photo {
    var id: String
    var image: CGImage
    var seconds: TimeInterval
    var isText = false

    init(_ id: String, _ image: CGImage, at seconds: TimeInterval, isText: Bool = false) { (self.id, self.image, self.seconds, self.isText) = (id, image, seconds, isText) }
}

private let day: TimeInterval = 86_400

private func shots(_ photos: [Photo]) throws -> [Duplicates.Shot] {
    Duplicates.sorted(try photos.map { .init(id: $0.id, date: start + $0.seconds, width: $0.image.width, height: $0.image.height, isText: $0.isText, look: try #require(Look($0.image))) })
}

/// Everything the app does to find them, from the photos themselves.
private func same(_ photos: [Photo]) throws -> [Lookalikes] {
    let shots = try shots(photos), pairs = Duplicates.pairs(in: shots), alike = Set(Duplicates.photos(in: pairs, of: shots))
    return Duplicates.same(in: shots, pairs: pairs, close: photos.filter { alike.contains($0.id) }.reduce(into: [:]) { $0[$1.id] = CloseLook($1.image) })
}

private func takes(_ photos: [Photo], without spares: Set<String> = [], within seconds: Int = 5) throws -> [[String]] {
    let found = try #require(Duplicates.takes(in: try shots(photos), without: spares)[seconds], "The slider doesn't stop there")
    #expect(found.allSatisfy { $0.kind == .takes && $0.copies.isEmpty }, "Which one is good is up to the owner")
    return found.map(\.photos)
}

@Test func findsAPhotoThatWasSavedAgain() throws {
    var photos = (1...40).map { Photo("other \($0)", scene(UInt64($0 + 100)), at: Double($0) * 5_000) }
    photos.append(Photo("whole", scene(1, width: 1600, height: 1200), at: 0))
    photos.append(Photo("sent", resaved(scene(1, width: 1600, height: 1200), width: 1280), at: 900 * day))
    photos.append(Photo("small", resaved(scene(1, width: 1600, height: 1200), width: 640, quality: 0.4), at: 901 * day))
    let found = try same(photos)
    #expect(found.map(\.photos) == [["whole", "sent", "small"]], "Only these three belong together")
    #expect(found.first?.copies == [["whole", "sent", "small"]])
    #expect(found.first?.kind == .same)
}

@Test func lookingAlikeIsNotEnough() throws {
    // The same room from the same spot, and somebody came in. The tiny version can't tell.
    let (empty, visited) = (scene(3), scene(3, guest: true))
    let (one, other) = (try #require(Look(empty)), try #require(Look(visited)))
    #expect(ComparableLook(one).isCopy(of: ComparableLook(other)), "Or this doesn't test anything")
    #expect(try same([Photo("empty", empty, at: 0), Photo("visited", visited, at: day)]).isEmpty)
    #expect(try same([Photo("empty", empty, at: 0), Photo("visited", resaved(visited, width: 300), at: day)]).isEmpty)
    // Nor is a guess: without a close look it says nothing.
    let pair = try shots([Photo("a", empty, at: 0), Photo("b", empty, at: day)])
    #expect(Duplicates.pairs(in: pair).count == 1)
    #expect(Duplicates.same(in: pair, pairs: Duplicates.pairs(in: pair), close: [:]).isEmpty)
    let close = try #require(CloseLook(empty))
    #expect(Duplicates.same(in: pair, pairs: Duplicates.pairs(in: pair), close: ["a": close]).isEmpty)
}

@Test func anEditedPhotoIsNotACopy() throws {
    let found = try same([Photo("first", scene(2), at: 0), Photo("warm", scene(2, isWarm: true), at: day), Photo("darker", scene(2, light: 0.6), at: 2 * day)])
    #expect(found.map(\.photos) == [["first", "warm", "darker"]])
    #expect(found.first?.copies == [], "Someone made these on purpose")
    #expect(found.first?.doubt == nil)
}

@Test func takesAreNotDuplicates() throws {
    let tries = [0, 0.02, 0.04].enumerated().map { Photo("take \($0.offset)", scene(3, moved: $0.element), at: Double($0.offset) * 4) }
    let all = tries + [Photo("next", scene(4), at: 12)]
    #expect(try same(all).isEmpty)
    #expect(try takes(all) == [["take 0", "take 1", "take 2"]], "What's in front of the camera next is another photo")
    #expect(try takes(all, within: 2).isEmpty, "They're four seconds apart")
    #expect(try takes(all, without: ["take 1"]).isEmpty, "With that one gone it's eight")
    #expect(try takes(all, without: ["take 1"], within: 10) == [["take 0", "take 2"]])
    // On a tripod nothing moves, so only the seconds between them say that these are two takes.
    let still = [Photo("a", scene(3), at: 0), Photo("b", scene(3), at: 2)]
    #expect(try same(still).isEmpty)
    #expect(try takes(still) == [["a", "b"]])
}

@Test func takesGoByTheNearestSecond() throws {
    // A phone writes down fractions, and plenty of cameras don't.
    func found(_ apart: Double, within seconds: Int) throws -> Bool { try takes([Photo("a", scene(3), at: 0), Photo("b", scene(3), at: apart)], within: seconds) == [["a", "b"]] }
    for (apart, seconds) in [(0.3, 1), (1, 1), (1.4, 1), (1.6, 2), (5.4, 5), (60, 60)] { #expect(try found(apart, within: seconds), "\(apart) within \(seconds)") }
    for (apart, seconds) in [(1.6, 1), (2, 1), (5.6, 5), (61, 60)] { #expect(try !found(apart, within: seconds), "\(apart) within \(seconds)") }
    // The slider has a stop for each of these.
    #expect(Duplicates.windows.prefix(10) == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
    #expect(Duplicates.windows.last == 60 && zip(Duplicates.windows, Duplicates.windows.dropFirst()).allSatisfy(<))
}

@Test func copiesMadeRightAwayAreStillCopies() throws {
    let whole = scene(3, width: 1600, height: 1200)
    #expect(try same([Photo("a", whole, at: 0), Photo("b", whole, at: 0)]).first?.copies == [["a", "b"]], "Imported twice")
    #expect(try same([Photo("a", whole, at: 0), Photo("b", resaved(whole, width: 1280), at: 2)]).first?.copies == [["a", "b"]], "Sent right after it was taken")
    // Two from a tripod, and a small one that could be from either.
    let found = try same([Photo("a", whole, at: 0), Photo("b", whole, at: 2), Photo("sent", resaved(whole, width: 1280), at: day)])
    #expect(found.map(\.photos) == [["a", "b", "sent"]])
    #expect(found.first?.copies == [], "Or the second shot would be called an extra")
    #expect(found.first?.doubt == .moments)
}

@Test func aPictureIsOnOneListOnly() throws {
    typealias Facts = Lookalikes.Facts
    var set = Lookalikes(photos: ["whole", "sent", "edited"], copies: [["whole", "sent"]], first: start, last: start)
    let facts = ["whole": Facts(width: 4032, height: 3024), "sent": Facts(width: 1280, height: 960), "edited": Facts(width: 4032, height: 3024)]
    set.mark(facts)
    #expect(set.extras == ["sent"])
    #expect(set.spares(facts) == ["sent", "edited"], "The whole one stands for all three among the takes")
    #expect(Lookalikes(kind: .takes, photos: ["whole", "next"], copies: [], first: start, last: start).id != set.id, "An answer about one isn't about the other")
}

@Test func aSlowPanIsNotOneLongSet() throws {
    let found = try takes((0..<12).map { Photo("pan \($0)", scene(5, moved: Double($0) * 0.05), at: Double($0) * 5) })
    #expect(found.allSatisfy { $0.count <= 5 }, "\(found)")
}

@Test func nothingToSeeMeansNothingToCompare() throws {
    let dark = canvas(400, 300) { $0.setFillColor(gray: 0.02, alpha: 1); $0.fill(CGRect(x: 0, y: 0, width: 400, height: 300)) }
    let pocket = [Photo("pocket", dark, at: 0), Photo("bag", dark, at: 4)]
    #expect(try same(pocket).isEmpty && takes(pocket).isEmpty)
    #expect(try same([]).isEmpty && takes([]).isEmpty)
    // Stretched to the same square they'd match, but one's a square and one isn't.
    #expect(try same([Photo("wide", scene(6), at: 0), Photo("square", scene(6, width: 300), at: day)]).isEmpty)
}

/// A letter, or a chat, where only one word is different.
private func page(_ word: Int, width: Int = 600, height: Int = 800, bubbles: Bool = false) -> CGImage {
    canvas(width, height) { context in
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for line in 0..<12 {
            context.setFillColor(bubbles && line.isMultiple(of: 3) ? CGColor(srgbRed: 0.1, green: 0.5, blue: 1, alpha: 1) : CGColor(gray: 0.45, alpha: 1))
            context.fill(CGRect(x: 60, y: 60 + line * height / 14, width: width * (30 + line * 37 % 50) / 100 + (line == word ? 3 : 0), height: height / 50))
        }
    }
}

@Test func aChangedWordIsNeverMarked() throws {
    func found(_ one: CGImage, _ other: CGImage, isText: Bool = false) throws -> Lookalikes? { try same([Photo("a", one, at: 0, isText: isText), Photo("b", other, at: day, isText: isText)]).first }
    for (one, other) in [(page(3), page(4)), (page(3, width: 590, height: 1280, bubbles: true), page(4, width: 590, height: 1280, bubbles: true))] {
        let pair = try found(one, other), set = try #require(pair, "Too small a change to see, so it has to be shown with a warning")
        #expect(set.copies.isEmpty)
        #expect(set.doubt == .words, "A letter, and a chat someone sent, which Photos doesn't call a screenshot")
    }
    #expect(try found(scene(9), scene(9), isText: true)?.doubt == .words)
    #expect(try found(scene(9), scene(9))?.copies == [["a", "b"]])
    // Nobody takes a screenshot at half the size. That's one that was sent.
    let chat = page(3, width: 1180, height: 2560, bubbles: true)
    #expect(try found(chat, resaved(chat, width: 885))?.copies == [["a", "b"]])
    #expect(try same([Photo("a", chat, at: 0), Photo("b", chat, at: 0)]).first?.copies == [["a", "b"]], "Imported twice")
    // Two chats, and a small one that could be from either.
    let three = try same([Photo("a", chat, at: 0), Photo("b", page(4, width: 1180, height: 2560, bubbles: true), at: day), Photo("sent", resaved(chat, width: 885), at: 2 * day)])
    #expect(three.first?.photos.count == 3 && three.first?.copies == [] && three.first?.doubt == .words)
    #expect(try same([Photo("photo", scene(2), at: 0), Photo("read as a drawing", scene(2, light: 0.6), at: day, isText: true)]).count == 1, "One of them isn't text, so this is an edit")
}

@Test func aChatWithOtherWordsIsAnotherChat() throws {
    let (one, other) = (page(3, width: 590, height: 1280, bubbles: true), canvas(590, 1280) { context in
        context.draw(page(3, width: 590, height: 1280, bubbles: true), in: CGRect(x: 0, y: 0, width: 590, height: 1280))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 150, y: 400, width: 200, height: 60))
    })
    #expect(try same([Photo("a", one, at: 0), Photo("b", other, at: day)]).isEmpty)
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
    let looks = ["a": SavedLook(look: try #require(Look(scene(7))), close: CloseLook(scene(7)), changed: start), "b": SavedLook(look: try #require(Look(scene(8))), changed: nil)]
    try store.save(looks)
    #expect(store.load() == looks)
    let file = try #require(FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first)
    #expect(try Data(contentsOf: file).count < 6_000, "Four thousand bytes for a close look, and a few hundred for the rest")
    try Data("not a list".utf8).write(to: file)
    #expect(store.load().isEmpty, "It starts over")
}
