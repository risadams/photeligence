import CoreGraphics
import Foundation
import ImageIO
import PhotoReading
import UniformTypeIdentifiers

public struct ProbeRecord: Codable, Sendable {
    public var order: Int
    public var date: Date?
    public var hasLocation: Bool
    public var reading: PhotoReading?
    /// Activities the built-in model claimed that SigLIP 2 didn't see.
    public var droppedActivities: [Activity] = []
    public var visionLabels: [String]
    public var faces: Int
    public var failure: ReadFailure?
    public var failureDetail: String?
    /// How the copy was found, or why there wasn't one.
    public var copyNote: String?
    public var seconds: Double
    /// Time to get the photo, including any download.
    public var loadSeconds: Double = 0
    public var inputTokens: Int
    public var outputTokens: Int
    /// Kept out of the JSON; the report embeds it.
    public var thumbnail: Data?

    enum CodingKeys: String, CodingKey {
        case order, date, hasLocation, reading, droppedActivities, visionLabels, faces, failure, failureDetail, copyNote, seconds, loadSeconds, inputTokens, outputTokens
    }
}

public struct ProbeSummary: Codable, Sendable, Equatable {
    public var libraryTotal: Int
    public var sampled: Int
    public var read: Int
    public var failures: [String: Int]
    public var photosPerSecond: Double
    public var withLocation: Int
    public var withFaces: Int
    public var withActivity: Int
    public var withOccasion: Int
    public var droppedActivities: Int
    public var copies: [String: Int]
    public var downloadSeconds: Double
    public var kinds: [String: Int]

    /// How long the whole library would take at the measured rate.
    public var fullLibrarySeconds: Double? {
        photosPerSecond > 0 ? Double(libraryTotal) / photosPerSecond : nil
    }

    public init(records: [ProbeRecord], libraryTotal: Int, wallSeconds: Double) {
        let read = records.filter { $0.reading != nil }
        self.libraryTotal = libraryTotal
        sampled = records.count
        self.read = read.count
        failures = Dictionary(grouping: records.compactMap(\.failure), by: \.rawValue).mapValues(\.count)
        photosPerSecond = wallSeconds > 0 ? Double(read.count) / wallSeconds : 0
        withLocation = records.count(where: \.hasLocation)
        withFaces = read.count { $0.faces > 0 }
        withActivity = read.count { !($0.reading?.activities.isEmpty ?? true) }
        withOccasion = read.count { !($0.reading?.occasionTags.isEmpty ?? true) }
        droppedActivities = read.reduce(0) { $0 + $1.droppedActivities.count }
        let downloads = records.filter { $0.copyNote == LoadedPhoto.downloaded }.map(\.loadSeconds)
        downloadSeconds = downloads.isEmpty ? 0 : downloads.reduce(0, +) / Double(downloads.count)
        copies = Dictionary(grouping: records.compactMap(\.copyNote), by: { $0 }).mapValues(\.count)
        kinds = Dictionary(grouping: read.compactMap { $0.reading?.kind.rawValue }, by: { $0 }).mapValues(\.count)
    }

    public static func duration(_ seconds: Double) -> String {
        switch seconds {
        case ..<90: "\(Int(seconds.rounded())) seconds"
        case ..<5400: "\(Int((seconds / 60).rounded())) minutes"
        default: "\((seconds / 3600).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US")))) hours"
        }
    }

    /// Counts only. Safe to paste somewhere: no captions, tags, dates or places.
    public var lines: [String] {
        func share(_ n: Int, of total: Int) -> String {
            total == 0 ? "0" : "\(n) of \(total) (\(Int((Double(n) / Double(total) * 100).rounded()))%)"
        }
        var out = [
            "Read \(share(read, of: sampled)) sampled photos",
        ]
        if photosPerSecond > 0 {
            out.append(String(format: "Speed: one photo every %.1f seconds", locale: Locale(identifier: "en_US"), 1 / photosPerSecond))
        }
        if let full = fullLibrarySeconds { out.append("Whole library of \(libraryTotal): about \(Self.duration(full)) on this Mac") }
        out.append("Has a location: \(share(withLocation, of: sampled))")
        out.append("Has a face: \(share(withFaces, of: read))")
        out.append("Has an activity: \(share(withActivity, of: read))")
        out.append("Activities dropped because SigLIP 2 disagreed: \(droppedActivities)")
        out.append("Has an occasion: \(share(withOccasion, of: read))")
        out.append("Kinds: " + kinds.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        if !failures.isEmpty {
            out.append("Not read: " + failures.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        }
        if downloadSeconds > 0 {
            out.append(String(format: "Downloading: %.1f seconds per photo on average", locale: Locale(identifier: "en_US"), downloadSeconds))
        }
        if !copies.isEmpty {
            out.append("Copies: " + copies.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        }
        return out
    }
}

public struct ProbeRun: Sendable {
    /// The model mostly works one photo at a time. Two keeps it busy while the next loads.
    public static let parallel = 2

    let reader: CheckedReader
    public init() async throws { reader = try await CheckedReader() }

    public func callAsFunction(_ set: ProbeSet, progress: @escaping @Sendable (Int) async -> Void) async -> ([ProbeRecord], ProbeSummary) {
        // The first read loads the model, which would distort the timings.
        for item in set.items.prefix(5) {
            if let image = await item.load(PhotoLoader.pixels).image { _ = await reader.read(image); break }
        }
        let clock = ContinuousClock()
        let start = clock.now
        var records: [ProbeRecord] = []
        await withTaskGroup(of: ProbeRecord.self) { group in
            var waiting = set.items.enumerated().makeIterator()
            func addNext() {
                guard !Task.isCancelled, let (order, item) = waiting.next() else { return }
                group.addTask { await self.record(item, order: order) }
            }
            for _ in 0..<Self.parallel { addNext() }
            for await record in group {
                records.append(record)
                await progress(records.count)
                addNext()
            }
        }
        records.sort { $0.order < $1.order }
        return (records, ProbeSummary(records: records, libraryTotal: set.total, wallSeconds: (clock.now - start).seconds))
    }

    func record(_ item: ProbeItem, order: Int) async -> ProbeRecord {
        var record = ProbeRecord(
            order: order, date: item.date, hasLocation: item.hasLocation, visionLabels: [], faces: 0,
            seconds: 0, inputTokens: 0, outputTokens: 0)
        let clock = ContinuousClock()
        let start = clock.now
        let loaded = await item.load(PhotoLoader.pixels)
        record.loadSeconds = (clock.now - start).seconds
        record.copyNote = loaded.note
        guard let image = loaded.image else {
            record.failure = .noLocalImage
            return record
        }
        record.thumbnail = Self.jpeg(image)
        async let labels = reader.reader.classify(image)
        async let faces = reader.reader.countFaces(image)
        let (outcome, dropped) = await reader.read(image)
        record.visionLabels = await labels
        record.faces = (try? await faces) ?? 0
        record.seconds = outcome.seconds
        record.inputTokens = outcome.inputTokens
        record.outputTokens = outcome.outputTokens
        switch outcome.result {
        case .success(let reading):
            record.reading = reading
            record.droppedActivities = dropped
        case .failure(let error):
            record.failure = error.failure
            record.failureDetail = error.detail
        }
        return record
    }

    static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.6, kCGImageDestinationImageMaxPixelSize: 420]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
