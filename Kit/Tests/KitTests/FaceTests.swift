import Albums
import Foundation
import Testing
@testable import Faces
@testable import Sharing

/// Made-up faces. Each person is a fixed direction, and each photo of them wobbles around it.
private struct Crowd {
    private var random = SystemRandomNumberGenerator()
    private var seed: UInt64 = 1

    mutating func next() -> Float {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Float(Double(seed >> 33) / Double(UInt64(1) << 31)) - 0.5
    }

    mutating func someone() -> [Float] { (0..<FacePrint.length).map { _ in next() } }

    /// A wobble of 1 gives a likeness of about 0.7 to the person's true face.
    mutating func face(_ person: [Float], wobble: Float = 0.8, quality: Float = 0.6) -> FoundFace {
        FoundFace(box: CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2), quality: quality, print: FacePrint(person.map { $0 + next() * wobble })!)
    }
}

private func photo(_ id: String, day: Int) -> Photo {
    Photo(id: id, date: Date(timeIntervalSinceReferenceDate: Double(day) * 86400 + 800_000_000), spot: nil, place: nil, isScreenshot: false)
}

@Test func peopleAreGroupedAndStrangersAreNot() {
    var crowd = Crowd()
    let (maya, theo) = (crowd.someone(), crowd.someone())
    var photos = (0..<12).map { PhotoFaces(id: "both\($0)", faces: [crowd.face(maya), crowd.face(theo)]) }
    photos += (0..<5).map { PhotoFaces(id: "maya\($0)", faces: [crowd.face(maya)]) }
    photos += (0..<30).map { _ in PhotoFaces(id: UUID().uuidString, faces: [crowd.face(crowd.someone())]) }
    let groups = People.group(photos).filter { $0.sure.count >= People.fewestPhotos }
    #expect(groups.map(\.sure.count).sorted() == [12, 17])
}

/// The clearest photo of someone isn't always the most typical one. It used to be left as a person of its own,
/// and with nine photos in the rest, nobody was asked about.
@Test func aLoneFaceJoinsThePersonItMatches() {
    var crowd = Crowd()
    let maya = crowd.someone()
    var photos = [PhotoFaces(id: "odd", faces: [crowd.face(maya, wobble: 1.5, quality: 0.9)])]
    photos += (0..<9).map { PhotoFaces(id: "\($0)", faces: [crowd.face(maya)]) }
    #expect(People.group(photos).map(\.sure.count) == [10])
}

@Test func peopleKeepTheirIdentityWhenPhotosArrive() throws {
    var crowd = Crowd()
    let maya = crowd.someone()
    var photos = (0..<10).map { PhotoFaces(id: "\($0)", faces: [crowd.face(maya)]) }
    let first = try #require(People.group(photos).first)
    photos += (10..<20).map { PhotoFaces(id: "\($0)", faces: [crowd.face(maya)]) }
    let second = People.group(photos, known: [first.person])
    #expect(second.count == 1 && second[0].person.id == first.person.id && second[0].sure.count == 20)
}

@Test func nobodyIsInAPhotoTwice() {
    var crowd = Crowd()
    let maya = crowd.someone()
    let photos = (0..<10).map { PhotoFaces(id: "\($0)", faces: [crowd.face(maya), crowd.face(maya, wobble: 1.2)]) }
    let group = People.group(photos).max { $0.sure.count < $1.sure.count }
    #expect(group?.sure.count == 10)
}

@Test func aNameFromAnotherDeviceFindsTheRightPerson() throws {
    var crowd = Crowd()
    let (maya, theo) = (crowd.someone(), crowd.someone())
    // Together in most photos, so overlap alone would mix them up.
    let photos = (0..<16).map { PhotoFaces(id: "\($0)", faces: $0 < 12 ? [crowd.face(maya), crowd.face(theo)] : $0 < 14 ? [crowd.face(maya)] : [crowd.face(theo)]) }
    let groups = People.group(photos)
    let mayas = Set((0..<14).map(String.init))
    let named = Decision(proposal: "person-from-mac", kind: .person, title: "Maya", album: "album", offered: mayas.union(["not looked at yet"]), added: mayas)
    let linked = People.link(groups, to: [named], looked: Set(photos.map(\.id)))
    let mine = try #require(linked.first { $0.person.link == "person-from-mac" })
    #expect(Set(mine.sure.map(\.photo)) == mayas)
    #expect(linked.count { $0.person.link != nil } == 1)

    // Named people aren't asked about again. Theo still is.
    let all = photos.enumerated().map { photo($1.id, day: $0) }
    let proposals = Proposer.proposals(for: all, people: People.proposals(for: linked, photos: all, decisions: [named]), decisions: [named])
    #expect(proposals.map(\.title) == [""])
    #expect(proposals.first?.reason == "This face is in 14 photos from 2026, often in the same ones as Maya.")
}

@Test func moreOfANamedPersonComesBackAsAProposal() throws {
    var crowd = Crowd()
    let maya = crowd.someone()
    let photos = (0..<14).map { PhotoFaces(id: "\($0)", faces: [crowd.face(maya)]) }
    let groups = People.group(photos)
    let old = Set((0..<12).map(String.init))
    let named = Decision(proposal: try #require(groups.first).person.proposal, kind: .person, title: "Maya", album: "album", offered: old, added: old)
    let all = photos.enumerated().map { photo($1.id, day: $0) }
    let more = Proposer.proposals(for: all, people: People.proposals(for: groups, photos: all, decisions: [named]), decisions: [named])
    #expect(more.map(\.title) == ["Maya"] && more.first?.sure == ["12", "13"])
}

@Test func facePrintsSurviveBeingStored() throws {
    var crowd = Crowd()
    let values = crowd.someone()
    let size = values.reduce(0) { $0 + $1 * $1 }.squareRoot()
    let print = try #require(FacePrint(values))
    let likeness = zip(print.values, values).reduce(0) { $0 + $1.0 * $1.1 / size }
    #expect(likeness > 0.999)
    #expect(FacePrint([Float](repeating: .nan, count: 512)) == nil && FacePrint([1, 2]) == nil)
}

@Test func faceDataIsKeptOutOfBackupsAndCanBeDeleted() async throws {
    var crowd = Crowd()
    let folder = URL.temporaryDirectory.appending(path: "faces-\(UUID().uuidString)", directoryHint: .isDirectory)
    let store = FaceStore(folder: folder)
    let photos = [PhotoFaces(id: "a", faces: [crowd.face(crowd.someone())]), PhotoFaces(id: "b", faces: [])]
    for photo in photos { try await store.add(photo, round: 0) }
    #expect(await store.load().photos == ["a": photos[0], "b": photos[1]])
    #expect(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    // If that's ever lost, the next save puts it back.
    var (again, values) = (folder, URLResourceValues())
    values.isExcludedFromBackup = false
    try again.setResourceValues(values)
    try await store.add(photos[0], round: 0)
    again.removeAllCachedResourceValues()
    #expect(try again.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    try await store.replace(with: [PhotoFaces(id: "a", faces: [])], round: 1)
    #expect(try String(contentsOf: folder.appending(path: "faces-v1.jsonl"), encoding: .utf8).contains("print") == false)
    try await store.deleteEverything(round: 2)
    #expect(!FileManager.default.fileExists(atPath: folder.path))
    // Asked for before the delete, but running after it.
    try await store.add(photos[0], round: 1)
    try await store.save(.init(handled: ["x"]), round: 1)
    #expect(!FileManager.default.fileExists(atPath: folder.path))
}

@Test func theFaceSettingTravelsAndTheNewestWins() async throws {
    let folder = URL.temporaryDirectory.appending(path: "settings-\(UUID().uuidString)", directoryHint: .isDirectory)
    let mailbox = Mailbox(folder: folder)
    let (old, new) = (SharedSettings(matchFaces: true, facesDeleted: nil, date: .now - 60), SharedSettings(matchFaces: false, facesDeleted: .now, date: .now))
    for settings in [new, old] {
        var parcel = Parcel(device: "mac", readings: [], decisions: [], cloud: [:])
        parcel.settings = settings
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try JSONEncoder().encode(parcel).write(to: file)
        try await mailbox.receive(file, id: parcel.id)
    }
    let delivery = try #require(await mailbox.open(find: { _ in [:] }))
    #expect(delivery.opened.settings == new)
    try await mailbox.finish(delivery)
    #expect(await mailbox.isUnsent(new) == false)
    #expect(await mailbox.open(find: { _ in [:] }) == nil)
}

@Test func aligningPutsAFaceOnTheTemplate() throws {
    // The template itself, turned, doubled in size and moved.
    let there = CGAffineTransform(translationX: 40, y: -7).rotated(by: 0.6).scaledBy(x: 2, y: 2)
    let back = try #require(FaceReader.transform(from: FaceReader.template.map { $0.applying(there) }))
    for point in FaceReader.template {
        let round = point.applying(there).applying(back)
        #expect(abs(round.x - point.x) < 0.001 && abs(round.y - point.y) < 0.001)
    }
}

/// Two people in exactly the same photos can't be told apart by photos, so neither gets the name.
@Test func aNameIsNotGuessedWhenTwoPeopleFitIt() {
    var crowd = Crowd()
    let (maya, theo) = (crowd.someone(), crowd.someone())
    let photos = (0..<12).map { PhotoFaces(id: "\($0)", faces: [crowd.face(maya), crowd.face(theo)]) }
    let all = Set(photos.map(\.id))
    let named = Decision(proposal: "mac", kind: .person, title: "Maya", album: "album", offered: all, added: all)
    #expect(People.link(People.group(photos), to: [named], looked: all).allSatisfy { $0.person.link == nil })
}

@Test func someoneForgottenDoesNotTakeTheirPartnerWithThem() throws {
    var crowd = Crowd()
    let (maya, theo) = (crowd.someone(), crowd.someone())
    var photos = (0..<16).map { PhotoFaces(id: "\($0)", faces: $0 < 13 ? [crowd.face(maya), crowd.face(theo)] : [crowd.face(theo)]) }
    // Maya is in one photo twice, as in a mirror.
    photos[0].faces.append(crowd.face(maya))
    let all = Set(photos.map(\.id))
    let mayas = Set((0..<13).map(String.init))
    var forgotten = Decision(proposal: "mac", kind: .person, title: "", album: nil, offered: mayas, added: [])
    forgotten.isForgotten = true
    let linked = People.link(People.group(photos), to: [forgotten], looked: all)
    let hers = linked.filter { $0.person.link == "mac" }
    #expect(hers.count == 1 && Set(hers[0].sure.map(\.photo)) == mayas)
    let gone = People.faces(of: hers, in: photos)
    #expect(gone["0"]?.count == 2)
    for (photo, faces) in gone { photos[Int(photo)!].faces.removeAll(where: faces.contains) }
    #expect(photos.allSatisfy { $0.faces.count == 1 })
    // Theo is now the best fit for that decision, and must be left alone.
    let after = People.link(People.group(photos), to: [forgotten], looked: all, handled: ["mac"])
    #expect(after.count == 1 && after[0].person.link == nil && after[0].sure.count == 16)
}

@Test func someoneTheOwnerDidNotKnowComesBackAfterMorePhotos() throws {
    var crowd = Crowd()
    let maya = crowd.someone()
    func asked(_ count: Int, _ decisions: [Decision], known: [Person] = []) -> (proposals: [Proposal], groups: [Group]) {
        let photos = (0..<count).map { PhotoFaces(id: "\($0)", faces: [crowd.face(maya)]) }
        let all = photos.enumerated().map { photo($1.id, day: $0) }
        let groups = People.group(photos, known: known)
        return (Proposer.proposals(for: all, people: People.proposals(for: groups, photos: all, decisions: decisions), decisions: decisions), groups)
    }
    let first = asked(12, [])
    let stranger = try #require(first.proposals.first)
    let skipped = Decision(proposal: stranger.id, kind: .person, title: "", album: nil, offered: Set(stranger.sure), added: [])
    let known = first.groups.map(\.person)
    #expect(asked(21, [skipped], known: known).proposals.isEmpty)
    #expect(asked(22, [skipped], known: known).proposals.map(\.id) == [stranger.id])
}

/// The other device deletes face data, but this one has changed the setting since.
@Test func aDeleteCountsEvenIfTheSettingChangedLater() {
    let start = Date(timeIntervalSinceReferenceDate: 0)
    let deleted = SharedSettings(matchFaces: false, facesDeleted: start + 10, date: start + 10)
    let later = SharedSettings(matchFaces: true, facesDeleted: nil, date: start + 20)
    // It didn't know about the delete, so that mustn't start the measuring again.
    let expected = SharedSettings(matchFaces: false, facesDeleted: start + 10, date: start + 20)
    #expect(later.merged(with: deleted) == expected && deleted.merged(with: later) == expected)
    #expect(expected.merged(with: later) == expected && later.merged(with: expected) == expected)
    // Turned on again by someone who knew.
    let again = SharedSettings(matchFaces: true, facesDeleted: start + 10, date: start + 30)
    #expect(expected.merged(with: again) == again && again.merged(with: deleted) == again)
}

/// Face data is only ever on the device that made it. This is what goes to iCloud.
@Test func parcelsHoldNoFaceData() throws {
    var forgotten = Decision(proposal: "p", kind: .person, title: "Maya", album: "a", offered: ["1"], added: ["1"])
    forgotten.isForgotten = true
    var parcel = Parcel(device: "mac", readings: [SavedReading(id: "1", reading: nil, failure: nil, faces: 2)], decisions: [forgotten], cloud: ["1": "cloud"])
    parcel.settings = SharedSettings(matchFaces: true, facesDeleted: .now)
    #expect(parcel.open(local: ["cloud": ["here"]]).decisions.first?.isForgotten == true, "Other devices must hear that a face should go")
    let text = try #require(String(data: JSONEncoder().encode(parcel), encoding: .utf8))
    for word in ["print", "bytes", "quality", "box", "average"] { #expect(!text.contains(word), "\(word)") }
}

/// Points like these came from the simulator, whose landmark finder is broken. They made strangers look alike.
@Test func pointsThatDoNotLookLikeAFaceAreRejected() throws {
    func misfit(_ points: [(Double, Double)]) throws -> CGFloat {
        let points = points.map { CGPoint(x: $0.0, y: $0.1) }
        return FaceReader.misfit(points, try #require(FaceReader.transform(from: points)))
    }
    #expect(try misfit([(103, 121), (137, 122), (115, 142), (103, 163), (136, 163)]) < FaceReader.mostMisfit)
    #expect(try misfit([(118, 139), (122, 136), (128, 145), (127, 145), (133, 140)]) > FaceReader.mostMisfit)
    #expect(try misfit([(124, 124), (135, 112), (147, 128), (144, 131), (153, 121)]) > FaceReader.mostMisfit)
}

@Test func aContactPhotoSuggestsANameOnlyWhenItIsClear() throws {
    var crowd = Crowd()
    let (maya, theo, other) = (crowd.someone(), crowd.someone(), crowd.someone())
    let person = try #require(People.group((0..<12).map { PhotoFaces(id: "\($0)", faces: [crowd.face(maya)]) }).first).person
    let theirs = NamedFace(name: "Maya Example", print: crowd.face(maya).print)
    let others = [NamedFace(name: "Theo Example", print: crowd.face(theo).print), NamedFace(name: "Other Example", print: crowd.face(other).print)]
    #expect(People.name(for: person, among: others + [theirs]) == "Maya Example")
    #expect(People.name(for: person, among: others) == nil)
    #expect(People.name(for: person, among: []) == nil)
    // Two cards for one person are fine. A twin's card isn't.
    #expect(People.name(for: person, among: [theirs, theirs]) == "Maya Example")
    #expect(People.name(for: person, among: [theirs, NamedFace(name: "Twin Example", print: crowd.face(maya).print)]) == nil)
}
