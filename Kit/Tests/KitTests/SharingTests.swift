import Albums
import Foundation
import PhotoReading
import Testing
@testable import Sharing

/// Two devices with their own local IDs, and a stand-in for iCloud that copies parcels between them.
private final class Device {
    let name: String
    let mailbox: Mailbox
    /// Local IDs by iCloud ID, for what this device's library holds.
    var library: [String: [String]]
    var readings: [String: SavedReading] = [:]
    var decisions: [Decision] = []

    init(_ name: String, holds cloud: [String]) {
        self.name = name
        mailbox = Mailbox(folder: .temporaryDirectory.appending(path: "sharing-\(UUID().uuidString)", directoryHint: .isDirectory))
        library = Dictionary(uniqueKeysWithValues: cloud.map { ($0, ["\(name)-\($0)"]) })
    }

    func local(_ cloud: String...) -> Set<String> { Set(cloud.flatMap { library[$0]! }) }

    func post() async throws -> Bool {
        let unsent = await mailbox.unsent(readings: readings, decisions: decisions)
        guard !unsent.readings.isEmpty || !unsent.decisions.isEmpty else { return false }
        let cloud = library.reduce(into: [:]) { all, pair in pair.value.forEach { all[$0] = pair.key } }
        try await mailbox.post(Parcel(device: name, readings: unsent.readings, decisions: unsent.decisions, cloud: cloud), readings: unsent.readings.map(\.id))
        return true
    }

    func deliver(to other: Device) async throws {
        for id in await mailbox.waitingToSend() {
            try await other.mailbox.receive(#require(await mailbox.fileToSend(id)), id: id)
            await mailbox.sent(id)
        }
    }

    func open() async throws {
        let library = library
        guard let delivery = await mailbox.open(find: { ids in library.filter { ids.contains($0.key) } }) else { return }
        for reading in delivery.opened.readings { readings[reading.id] = reading }
        decisions = Decision.merge(delivery.opened.decisions, into: decisions)
        try await mailbox.finish(delivery)
    }

    func sync(to other: Device) async throws {
        _ = try await post()
        try await deliver(to: other)
        try await other.open()
    }
}

private func reading(_ id: String) -> SavedReading { SavedReading(id: id, reading: nil, failure: .blocked, faces: 2) }

private func decision(_ album: String?, _ offered: Set<String>, _ added: Set<String>, at time: TimeInterval) -> Decision {
    Decision(proposal: "trip-1", kind: .trip, title: "Big Sur", album: album, offered: offered, added: added, date: Date(timeIntervalSinceReferenceDate: time))
}

@Test func readingsArriveUnderTheOtherDevicesIDs() async throws {
    let mac = Device("mac", holds: ["a", "b"]), phone = Device("phone", holds: ["a", "b"])
    mac.readings = ["mac-a": reading("mac-a"), "mac-b": reading("mac-b")]
    try await mac.sync(to: phone)
    #expect(phone.readings.keys.sorted() == ["phone-a", "phone-b"])
    #expect(phone.readings["phone-a"]?.faces == 2)
    // Nothing new to say, in either direction.
    #expect(try await !mac.post())
    #expect(try await !phone.post(), "What arrived was sent back")
}

@Test func anApprovedTripIsNotSuggestedOnTheOtherDevice() async throws {
    let mac = Device("mac", holds: ["a", "b", "album"]), phone = Device("phone", holds: ["a", "b", "album"])
    mac.decisions = [decision("mac-album", mac.local("a", "b"), mac.local("a"), at: 100)]
    try await mac.sync(to: phone)
    #expect(phone.decisions == [decision("phone-album", phone.local("a", "b"), phone.local("a"), at: 100)])
}

@Test func undoReachesTheOtherDeviceAndOldNewsDoesNotReturn() async throws {
    let mac = Device("mac", holds: ["a", "album"]), phone = Device("phone", holds: ["a", "album"])
    mac.decisions = [decision("mac-album", mac.local("a"), mac.local("a"), at: 100)]
    _ = try await mac.post()
    var undone = decision(nil, [], [], at: 200)
    undone.isUndone = true
    mac.decisions = [undone]
    // Both parcels arrive together. The newest wins whatever order they're opened in.
    try await mac.sync(to: phone)
    #expect(phone.decisions.map(\.isUndone) == [true])
    #expect(Decision.merge([decision("x", [], [], at: 100)], into: phone.decisions) == phone.decisions)
}

@Test func partsWaitForPhotosThatHaveNotArrived() async throws {
    let mac = Device("mac", holds: ["a", "b", "album"]), phone = Device("phone", holds: ["a"])
    mac.readings = ["mac-a": reading("mac-a"), "mac-b": reading("mac-b")]
    mac.decisions = [decision("mac-album", mac.local("a", "b"), mac.local("a", "b"), at: 100)]
    try await mac.sync(to: phone)
    #expect(phone.readings.keys.sorted() == ["phone-a"])
    // Known about, though the album isn't here yet. That's what stops a second album.
    #expect(phone.decisions == [decision(nil, phone.local("a"), phone.local("a"), at: 100)])

    phone.library["b"] = ["phone-b"]
    phone.library["album"] = ["phone-album"]
    try await phone.open()
    #expect(phone.readings.keys.sorted() == ["phone-a", "phone-b"])
    #expect(phone.decisions == [decision("phone-album", phone.local("a", "b"), phone.local("a", "b"), at: 100)])
    #expect(await phone.mailbox.open(find: { _ in [:] }) == nil, "The parcel should be gone once everything in it is used")
}

@Test func aNewerChoiceHereBeatsAnOlderOneFromElsewhere() async throws {
    let mac = Device("mac", holds: ["a", "album"]), phone = Device("phone", holds: ["a", "album"])
    mac.decisions = [decision("mac-album", mac.local("a"), mac.local("a"), at: 100)]
    phone.decisions = [decision(nil, phone.local("a"), [], at: 150)]
    try await mac.sync(to: phone)
    #expect(phone.decisions[0].date == Date(timeIntervalSinceReferenceDate: 150))
    try await phone.sync(to: mac)
    #expect(mac.decisions[0].album == nil)
}

@Test func strangeParcelsAreSafe() async throws {
    let phone = Device("phone", holds: ["a"])
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try Data("not a parcel".utf8).write(to: file)
    try await phone.mailbox.receive(file, id: "../../escape")
    try await phone.mailbox.receive(file, id: UUID().uuidString)
    var newer = Parcel(device: "future", readings: [reading("a")], decisions: [], cloud: ["a": "a"])
    newer.version = 99
    try JSONEncoder().encode(newer).write(to: file)
    try await phone.mailbox.receive(file, id: newer.id)
    try await phone.open()
    #expect(phone.readings.isEmpty)
}

@Test func decisionsSavedBeforeSharingStillLoad() throws {
    let old = #"[{"proposal":"trip-2026-10-09","kind":"trip","title":"Big Sur","album":"A/L0/040","offered":["1","2"],"added":["1"],"date":788918400}]"#
    let decisions = try JSONDecoder().decode([Decision].self, from: Data(old.utf8))
    #expect(decisions[0].added == ["1"] && !decisions[0].isUndone)
}

// MARK: Taking back

@Test func aDeletedPhotosReadingIsTakenOutOfICloud() async throws {
    let mac = Device("mac", holds: ["a", "b", "c"]), phone = Device("phone", holds: ["a", "b", "c"])
    mac.readings = ["mac-a": reading("mac-a"), "mac-b": reading("mac-b"), "mac-c": reading("mac-c")]
    _ = try await mac.post()
    let first = await mac.mailbox.waitingToSend()
    try await mac.deliver(to: phone)
    try await phone.open()

    mac.library["b"] = nil
    mac.readings["mac-b"] = nil
    try await mac.mailbox.takeBack(["mac-b"])
    #expect(await mac.mailbox.waitingToDelete() == first)
    // What else was in it goes out again, without the one that's gone.
    #expect(try await mac.post())
    let second = await mac.mailbox.waitingToSend()
    #expect(second.count == 1 && second != first)
    let parcel = try JSONDecoder().decode(Parcel.self, from: Data(contentsOf: #require(await mac.mailbox.fileToSend(second[0]))))
    #expect(parcel.ids == ["a", "c"])

    await mac.mailbox.deleted(first[0])
    #expect(await mac.mailbox.waitingToDelete().isEmpty)
    #expect(await mac.mailbox.waitingToSend() == second)
    // The others already have it all, and don't send it back.
    try await mac.deliver(to: phone)
    try await phone.open()
    #expect(try await !phone.post())
}

@Test func whatWasTakenBackBeforeItWasSentIsNeverSent() async throws {
    let mac = Device("mac", holds: ["a"])
    mac.readings = ["mac-a": reading("mac-a")]
    _ = try await mac.post()
    let id = try #require(await mac.mailbox.waitingToSend().first)
    let file = try #require(await mac.mailbox.fileToSend(id))
    try await mac.mailbox.takeBack(["mac-a"])
    #expect(await mac.mailbox.waitingToSend().isEmpty)
    #expect(await mac.mailbox.fileToSend(id) == nil)
    #expect(!FileManager.default.fileExists(atPath: file.path))
    // It may have been on its way up at the time, so it's deleted there too.
    #expect(await mac.mailbox.waitingToDelete() == [id])
}

@Test func aPhotoThatIsPutBackIsSharedAgain() async throws {
    let mac = Device("mac", holds: ["a"]), phone = Device("phone", holds: ["a"])
    mac.readings = ["mac-a": reading("mac-a")]
    try await mac.sync(to: phone)
    // Hidden on both, then shown again and read afresh by the phone.
    for device in [mac, phone] { try await device.mailbox.takeBack(["\(device.name)-a"]) }
    mac.readings = [:]
    try await phone.sync(to: mac)
    #expect(mac.readings.keys.sorted() == ["mac-a"])
}

@Test func onlyTheDeviceThatSentItTakesItBack() async throws {
    let mac = Device("mac", holds: ["a", "b"]), phone = Device("phone", holds: ["a", "b"])
    mac.readings = ["mac-a": reading("mac-a"), "mac-b": reading("mac-b")]
    try await mac.sync(to: phone)
    phone.readings["phone-a"] = nil
    try await phone.mailbox.takeBack(["phone-a"])
    #expect(await phone.mailbox.waitingToDelete().isEmpty)
    #expect(try await !phone.post(), "The rest would go out once per device")
}

@Test func takingBackSurvivesARelaunch() async throws {
    let folder = URL.temporaryDirectory.appending(path: "sharing-\(UUID().uuidString)", directoryHint: .isDirectory)
    var parcel: Parcel { Parcel(device: "mac", readings: [reading("a"), reading("b")], decisions: [], cloud: ["a": "a", "b": "b"]) }
    let sent = parcel
    try await Mailbox(folder: folder).post(sent, readings: ["a", "b"])
    try await Mailbox(folder: folder).takeBack(["a"])
    let mailbox = Mailbox(folder: folder)
    #expect(await mailbox.waitingToDelete() == [sent.id])
    #expect(await mailbox.unsent(readings: ["b": reading("b")], decisions: []).readings.map(\.id) == ["b"])
    #expect(await !mailbox.isMade)
    await mailbox.noteMade()
    #expect(await Mailbox(folder: folder).isMade)

    await mailbox.forget()
    #expect(!FileManager.default.fileExists(atPath: folder.path))
    let afresh = Mailbox(folder: folder)
    #expect(await afresh.waitingToDelete().isEmpty)
    #expect(await !afresh.isMade)
}

@Test func whatIsLeftOfAParcelGoesWhenItIsTakenBack() async throws {
    let mac = Device("mac", holds: ["a", "b"]), phone = Device("phone", holds: ["a"])
    mac.readings = ["mac-a": reading("mac-a"), "mac-b": reading("mac-b")]
    _ = try await mac.post()
    let id = try #require(await mac.mailbox.waitingToSend().first)
    try await mac.deliver(to: phone)
    // Taken back while it was being opened. Finishing mustn't put the rest of it back.
    let library = phone.library
    let delivery = try #require(await phone.mailbox.open { ids in library.filter { ids.contains($0.key) } })
    await phone.mailbox.drop(id)
    try await phone.mailbox.finish(delivery)
    #expect(await phone.mailbox.open { _ in [:] } == nil)
}

@Test func recordsFromBeforeTakingBackStillLoad() async throws {
    let folder = URL.temporaryDirectory.appending(path: "sharing-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(#"{"readings":["a","b"],"decisions":{"trip-1":100},"settings":200}"#.utf8).write(to: folder.appending(path: "ledger-v1.json"))
    let mailbox = Mailbox(folder: folder)
    #expect(await mailbox.unsent(readings: ["a": reading("a")], decisions: []).readings.isEmpty)
    // There's no telling which parcel it was in.
    try await mailbox.takeBack(["a"])
    #expect(await mailbox.waitingToDelete().isEmpty)
    #expect(await mailbox.unsent(readings: ["b": reading("b")], decisions: []).readings.isEmpty)
}
