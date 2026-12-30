import Foundation
import PhotoReading
import Testing

@testable import ProbeCore

private func reading(_ activities: [Activity] = [], subject: PhotoReading.Subject = .people, scene: PlaceKind = .beach, occasion: Occasion = .none, things: [String] = []) -> PhotoReading {
    PhotoReading(caption: "A test", kind: .photo, subject: subject, activities: activities, scene: scene, occasion: occasion, things: things)
}

private func record(_ order: Int, _ reading: PhotoReading? = nil, seconds: Double = 1, failure: ReadFailure? = nil, faces: Int = 0, located: Bool = false) -> ProbeRecord {
    ProbeRecord(order: order, hasLocation: located, reading: reading, visionLabels: [], faces: faces, failure: failure, seconds: seconds, inputTokens: 0, outputTokens: 0)
}

@Test func sampleCoversTheWholeLibrary() {
    let picks = Sampling.spread(total: 10_000, limit: 200)
    #expect(picks.count == 200 && Set(picks).count == 200)
    #expect(picks.first! < 50 && picks.last! >= 9_950 && picks.last! < 10_000)
}

@Test func smallOrEmptyLibrariesAreFine() {
    #expect(Sampling.spread(total: 3, limit: 200) == [0, 1, 2])
    #expect(Sampling.spread(total: 0, limit: 200).isEmpty)
    #expect(Sampling.spread(total: 5, limit: 0).isEmpty)
}

@Test func summaryCountsAndEstimates() {
    let records = [
        record(0, reading([.hiking]), seconds: 1, faces: 2, located: true), record(1, reading(), seconds: 3),
        record(2, reading(), seconds: 2), record(3, failure: .noLocalImage), record(4, failure: .blocked, faces: 1),
    ]
    let summary = ProbeSummary(records: records, libraryTotal: 3_600, wallSeconds: 6)
    #expect(summary.read == 3 && summary.sampled == 5)
    #expect(summary.lines.contains("Speed: one photo every 2.0 seconds"))
    #expect(summary.failures == ["noLocalImage": 1, "blocked": 1])
    #expect(summary.withFaces == 1 && summary.withLocation == 1 && summary.withActivity == 1)
    #expect(summary.fullLibrarySeconds == 7_200)
    #expect(summary.lines.contains("Whole library of 3600: about 2.0 hours on this Mac"))
}

@Test func nothingReadGivesNoEstimate() {
    let summary = ProbeSummary(records: [record(0, failure: .noLocalImage)], libraryTotal: 10, wallSeconds: 1)
    #expect(summary.fullLibrarySeconds == nil && !summary.lines.contains { $0.hasPrefix("Speed") })
}

@Test func reportEscapesModelTextAndStaysOffline() throws {
    var hostile = reading(things: ["<script>alert(1)</script>", "\"quoted\" & more"])
    hostile.caption = "<img src=x onerror=alert(1)>"
    let records = [record(0, hostile), record(1, failure: .refused)]
    let page = Report.html(records, ProbeSummary(records: records, libraryTotal: 2, wallSeconds: 2))
    #expect(!page.contains("<script>alert") && !page.contains("<img src=x"))
    #expect(page.contains("&quot;quoted&quot; &amp; more"))
    #expect(!page.contains("http://") && !page.contains("https://"))
}

@Test func reportFolderIsPrivate() throws {
    let parent = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: parent) }
    let records = [record(0, reading())]
    let page = try Report.write(records, ProbeSummary(records: records, libraryTotal: 1, wallSeconds: 1), to: parent)
    let mode = try FileManager.default.attributesOfItem(atPath: page.deletingLastPathComponent().path)[.posixPermissions] as? Int
    #expect(mode == 0o700)
    let json = try String(contentsOf: page.deletingLastPathComponent().appending(path: "results.json"), encoding: .utf8)
    #expect(json.contains("\"caption\"") && !json.contains("thumbnail"))
}

@Test func missingCopiesSayWhy() {
    var missing = record(0, failure: .noLocalImage)
    missing.copyNote = "only in iCloud"
    let summary = ProbeSummary(records: [missing, record(1, reading())], libraryTotal: 2, wallSeconds: 1)
    #expect(summary.copies == ["only in iCloud": 1])
    #expect(summary.lines.contains("Copies: only in iCloud 1"))
}

