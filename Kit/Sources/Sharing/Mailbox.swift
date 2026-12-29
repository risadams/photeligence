import Albums
import Foundation

/// Parcels on disk: ones to send, and ones that arrived. Survives a crash at any point, because a parcel
/// is only removed once it's been dealt with, and dealing with one twice does no harm.
public actor Mailbox {
    /// What the other devices already know, so nothing is sent twice or echoed back.
    struct Ledger: Codable {
        var readings: Set<String> = []
        /// The date of the newest version shared, by proposal.
        var decisions: [String: Date] = [:]
        var settings: Date?
        /// The date of the newest version shared, by ID. Nil in files from before there were any.
        var wishes: [String: Date]?
    }

    /// Photos deleted before they reached this device never turn up. Stop looking after this long.
    static let patience: TimeInterval = 30 * 24 * 3600

    private let folder: URL
    private var outbox: URL { folder.appending(path: "outbox", directoryHint: .isDirectory) }
    private var inbox: URL { folder.appending(path: "inbox", directoryHint: .isDirectory) }
    private var ledgerFile: URL { folder.appending(path: "ledger-v1.json") }
    private var stateFile: URL { folder.appending(path: "sync-state-v1.json") }
    private var ledger: Ledger

    public init(folder: URL) {
        self.folder = folder
        ledger = (try? Data(contentsOf: folder.appending(path: "ledger-v1.json"))).flatMap { try? JSONDecoder().decode(Ledger.self, from: $0) } ?? Ledger()
    }

    // MARK: Sending

    /// The readings and decisions the other devices haven't had.
    public func unsent(readings: [String: SavedReading], decisions: [Decision]) -> (readings: [SavedReading], decisions: [Decision]) {
        (readings.values.filter { !ledger.readings.contains($0.id) },
         decisions.filter { (ledger.decisions[$0.proposal] ?? .distantPast) < $0.date })
    }

    public func unsent(_ wishes: [Wish]) -> [Wish] { wishes.filter { (ledger.wishes?[$0.id] ?? .distantPast) < $0.date } }

    public func isUnsent(_ settings: SharedSettings) -> Bool { settings.date > ledger.settings ?? .distantPast }

    /// Queues a parcel. `readings` are the local IDs that went into it.
    public func post(_ parcel: Parcel, readings: [String]) throws {
        try write(parcel, in: outbox)
        ledger.readings.formUnion(readings)
        for decision in parcel.decisions { ledger.decisions[decision.proposal] = decision.date }
        if let settings = parcel.settings { ledger.settings = settings.date }
        note(parcel.wishes ?? [])
        try saveLedger()
    }

    func waitingToSend() -> [String] { files(in: outbox).map { $0.deletingPathExtension().lastPathComponent } }
    func fileToSend(_ id: String) -> URL? {
        let file = outbox.appending(path: id + ".json")
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }
    func sent(_ id: String) { try? FileManager.default.removeItem(at: outbox.appending(path: id + ".json")) }

    // MARK: Receiving

    /// Kept as it came. A parcel from a newer version of the app waits here until this one is updated.
    func receive(_ file: URL, id: String) throws {
        // The name comes from iCloud, so make sure it can't point anywhere else.
        guard let id = UUID(uuidString: id)?.uuidString else { return }
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        try Data(contentsOf: file).write(to: inbox.appending(path: id + ".json"), options: .atomic)
    }

    public struct Delivery: Sendable {
        public var opened = Parcel.Opened()
        var parcels: [Parcel] = []
        var local: [String: [String]] = [:]
    }

    /// Opens everything that can be opened, oldest first. Nil if nothing has arrived.
    /// - Parameter find: Looks up local IDs by iCloud ID. Slow, so it's asked once for everything.
    public func open(find: @Sendable (Set<String>) async -> [String: [String]]) async -> Delivery? {
        let parcels = files(in: inbox).compactMap { file -> Parcel? in
            guard let data = try? Data(contentsOf: file), let parcel = try? JSONDecoder().decode(Parcel.self, from: data) else { return nil }
            return parcel.version <= Parcel.currentVersion ? parcel : nil
        }.sorted { $0.date < $1.date }
        guard !parcels.isEmpty else { return nil }
        var delivery = Delivery(parcels: parcels, local: await find(parcels.reduce(into: []) { $0.formUnion($1.ids) }))
        for opened in parcels.map({ $0.open(local: delivery.local) }) {
            delivery.opened.readings += opened.readings
            delivery.opened.decisions += opened.decisions
            delivery.opened.wishes += opened.wishes
            if let new = opened.settings { delivery.opened.settings = delivery.opened.settings?.merged(with: new) ?? new }
        }
        return delivery
    }

    /// Call once what was opened is safely saved. Keeps only the parts still waiting for photos.
    public func finish(_ delivery: Delivery) throws {
        ledger.readings.formUnion(delivery.opened.readings.map(\.id))
        for decision in delivery.opened.decisions {
            ledger.decisions[decision.proposal] = max(decision.date, ledger.decisions[decision.proposal] ?? .distantPast)
        }
        if let settings = delivery.opened.settings { ledger.settings = max(settings.date, ledger.settings ?? .distantPast) }
        note(delivery.opened.wishes)
        try saveLedger()
        for parcel in delivery.parcels {
            if let rest = parcel.open(local: delivery.local).leftover, rest.date.timeIntervalSinceNow > -Self.patience {
                if rest != parcel { try write(rest, in: inbox) }
            } else {
                try? FileManager.default.removeItem(at: inbox.appending(path: parcel.id + ".json"))
            }
        }
    }

    // MARK: Bookkeeping

    private func note(_ wishes: [Wish]) {
        for wish in wishes { ledger.wishes = (ledger.wishes ?? [:]).merging([wish.id: wish.date]) { max($0, $1) } }
    }

    func syncState() -> Data? { try? Data(contentsOf: stateFile) }
    func saveSyncState(_ data: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: stateFile, options: .atomic)
    }

    /// Forgets everything about sharing. Readings and decisions on this device aren't kept here, so they're untouched.
    public func forget() {
        try? FileManager.default.removeItem(at: folder)
        ledger = Ledger()
    }

    private func saveLedger() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(ledger).write(to: ledgerFile, options: .atomic)
    }

    private func write(_ parcel: Parcel, in place: URL) throws {
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        try JSONEncoder().encode(parcel).write(to: place.appending(path: parcel.id + ".json"), options: .atomic)
    }

    private func files(in place: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: place, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }
    }
}
