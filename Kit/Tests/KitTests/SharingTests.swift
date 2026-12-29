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
