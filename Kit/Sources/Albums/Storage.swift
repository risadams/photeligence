import Foundation
import PhotoReading

/// One finished reading, as kept on disk.
public struct SavedReading: Codable, Sendable, Equatable {
    public var id: String
    public var reading: PhotoReading?
    /// Set when the model won't read this photo, so it isn't tried forever.
    public var failure: ReadFailure?
    public var faces: Int
    /// Whether it's been searched for signs of holidays the model has no word for. Only photos from around then are, and
    /// ones read by an older version of the app haven't been.
    private var signsChecked: Bool?
    public var isCheckedForSigns: Bool { signsChecked ?? false }

    public init(id: String, reading: PhotoReading?, failure: ReadFailure? = nil, faces: Int = 0) {
        self.id = id
        self.reading = reading
        self.failure = failure
        self.faces = faces
    }

    /// Signs are tags like any other, so they can be searched for, described and taken off.
    public mutating func add(signs: [String]) {
        signsChecked = true
        guard var new = reading else { return }
        new.things += signs.filter { !new.things.contains($0) }
        reading = new
    }
}

/// Readings, one JSON line each. A full library takes hours to read, so each one is saved as it
/// finishes: a crash costs the photo in hand and nothing else.
public actor ReadingLog {
    private let file: URL
    private var handle: FileHandle?
    /// Goes up when everything is deleted. A reading that was finished before that but is saved after it is dropped.
    private var round = 0

    public init(folder: URL) { file = folder.appending(path: "readings-v1.jsonl") }

    /// Later lines win. A line cut short by a crash is skipped.
    public func load() -> [String: SavedReading] {
        guard let data = try? Data(contentsOf: file) else { return [:] }
        let decoder = JSONDecoder()
        return data.split(separator: UInt8(ascii: "\n")).reduce(into: [:]) { all, line in
            if let saved = try? decoder.decode(SavedReading.self, from: line) { all[saved.id] = saved }
        }
    }

    public func add(_ saved: SavedReading, round: Int) throws { try add([saved], round: round) }

    public func add(_ saved: [SavedReading], round: Int) throws {
        guard !saved.isEmpty, round >= self.round else { return }
        if handle == nil {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: file.path) { try Data().write(to: file) }
            handle = try FileHandle(forUpdating: file)
            // Close off a half-written last line, so the next one isn't lost with it.
            if let end = try handle?.seekToEnd(), end > 0 {
                try handle?.seek(toOffset: end - 1)
                if try handle?.read(upToCount: 1) != Data("\n".utf8) { try handle?.write(contentsOf: Data("\n".utf8)) }
            }
        }
        let encoder = JSONEncoder()
        try handle?.write(contentsOf: saved.reduce(into: Data()) { $0 += try encoder.encode($1) + Data("\n".utf8) })
    }

    /// Writes the file afresh without these photos, so what was read from them is really gone.
    /// Works from the file and not from a list in memory, so a reading saved a moment ago isn't lost.
    public func remove(_ ids: Set<String>) throws {
        struct Line: Decodable { var id: String }
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let decoder = JSONDecoder()
        let lines = try Data(contentsOf: file).split(separator: UInt8(ascii: "\n"))
        // A line cut short by a crash goes too. Nothing can say which photo it was about.
        let kept = lines.filter { line in (try? decoder.decode(Line.self, from: line)).map { !ids.contains($0.id) } ?? false }
        guard kept.count < lines.count else { return }
        try kept.reduce(into: Data()) { $0 += $1 + Data("\n".utf8) }.write(to: file, options: .atomic)
        // It's still open on the old file.
        try? handle?.close()
        handle = nil
    }

    public func deleteEverything(round: Int) throws {
        self.round = max(round, self.round)
        try? handle?.close()
        handle = nil
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        try FileManager.default.removeItem(at: file)
    }
}

/// What the owner approved and turned down.
public struct DecisionStore: Sendable {
    private let file: URL
    public init(folder: URL) { file = folder.appending(path: "decisions-v1.json") }

    /// Throws if the file is there but unreadable. Treating that as "no decisions" would offer every album again.
    public func load() throws -> [Decision] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try JSONDecoder().decode([Decision].self, from: Data(contentsOf: file))
    }

    public func save(_ decisions: [Decision]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(decisions).write(to: file, options: .atomic)
    }
}

/// Albums the owner described.
public struct WishStore: Sendable {
    private let file: URL
    public init(folder: URL) { file = folder.appending(path: "wishes-v1.json") }

    public func load() throws -> [Wish] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try JSONDecoder().decode([Wish].self, from: Data(contentsOf: file))
    }

    public func save(_ wishes: [Wish]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(wishes).write(to: file, options: .atomic)
    }

    /// Moves a file that can't be read out of the way, without deleting it.
    public func setAside() {
        try? FileManager.default.moveItem(at: file, to: file.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json"))
    }
}
