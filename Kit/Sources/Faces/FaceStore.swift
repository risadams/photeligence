import Foundation

/// Face data on disk. It never leaves this device: it isn't shared, and it's kept out of backups.
public actor FaceStore {
    /// What's remembered about people, apart from their faces.
    public struct Known: Codable, Sendable, Equatable {
        public var people: [Person] = []
        /// Decisions to delete a face that have been carried out here.
        public var handled: Set<String> = []

        public init(people: [Person] = [], handled: Set<String> = []) {
            self.people = people
            self.handled = handled
        }
    }

    private let folder: URL
    /// Goes up with each delete. A write that was asked for before the delete but runs after it is dropped.
    private var round = 0
    private var facesFile: URL { folder.appending(path: "faces-v1.jsonl") }
    private var peopleFile: URL { folder.appending(path: "people-v1.json") }

    public init(folder: URL) { self.folder = folder }

    /// Later lines win. A line cut short by a crash is skipped, and that photo is looked at again.
    public func load() -> (photos: [String: PhotoFaces], known: Known) {
        let decoder = JSONDecoder()
        let photos = ((try? Data(contentsOf: facesFile)) ?? Data()).split(separator: UInt8(ascii: "\n")).reduce(into: [String: PhotoFaces]()) { all, line in
            if let photo = try? decoder.decode(PhotoFaces.self, from: line) { all[photo.id] = photo }
        }
        let known = (try? Data(contentsOf: peopleFile)).flatMap { try? decoder.decode(Known.self, from: $0) } ?? Known()
        return (photos, known)
    }

    public func add(_ photo: PhotoFaces, round: Int) throws {
        guard round >= self.round else { return }
        try prepare()
        if !FileManager.default.fileExists(atPath: facesFile.path) { try Data().write(to: facesFile) }
        let handle = try FileHandle(forUpdating: facesFile)
        defer { try? handle.close() }
        // Close off a half-written last line, so this one isn't lost with it.
        let end = try handle.seekToEnd()
        if end > 0 {
            try handle.seek(toOffset: end - 1)
            if try handle.read(upToCount: 1) != Data("\n".utf8) { try handle.write(contentsOf: Data("\n".utf8)) }
        }
        try handle.write(contentsOf: JSONEncoder().encode(photo) + Data("\n".utf8))
    }

    public func save(_ known: Known, round: Int) throws {
        guard round >= self.round else { return }
        try prepare()
        try JSONEncoder().encode(known).write(to: peopleFile, options: .atomic)
    }

    /// Writes everything afresh, so faces that were taken out are really gone from the file.
    public func replace(with photos: [PhotoFaces], round: Int) throws {
        guard round >= self.round else { return }
        self.round = round
        try prepare()
        let encoder = JSONEncoder()
        try photos.reduce(into: Data()) { $0 += try encoder.encode($1) + Data("\n".utf8) }.write(to: facesFile, options: .atomic)
    }

    public func deleteEverything(round: Int) throws {
        self.round = max(round, self.round)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    private func prepare() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Every time, and not only when the folder is made. If this failed once, nothing else would notice.
        var folder = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
    }
}
