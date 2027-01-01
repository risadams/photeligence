import Albums
import Faces
import Foundation
import PhotoReading
@preconcurrency import Photos

/// Reads photos, and looks for faces in them, side by side. Reading takes seconds a photo and faces a fraction of one,
/// so neither waits for the other.
struct ReadingEngine: Sendable {
    /// What's still to be done with a photo.
    struct Needs: Sendable {
        var reading: Bool
        var faces: Bool
        /// Holidays from around when it was taken that the model has no word for. Empty once their signs have been looked for.
        var signs: Set<Festival> = []
    }

    private enum Job { case read, faces }

    /// The model mostly works on one photo, and the second loads meanwhile.
    private static let readsAtOnce = 2
    /// Mostly waiting for photos to load, perhaps from iCloud.
    #if os(macOS)
    private static let facesAtOnce = 4
    #else
    private static let facesAtOnce = 2
    #endif

    struct Result: Sendable {
        var id: String
        var saved: SavedReading?
        var faces: PhotoFaces?
        /// For a photo that was read before the app knew these holidays. Nil if they weren't looked for.
        var signs: [String]?
        /// What couldn't be done this time, for a reason that may pass.
        var failed = Needs(reading: false, faces: false)
    }

    let reader: CheckedReader
    /// Nil while face matching is off.
    let faceReader: FaceReader?

    init(faces: Bool) async throws {
        reader = try await CheckedReader()
        faceReader = faces ? try await FaceReader() : nil
    }

    /// Stops when the task that's reading the stream is cancelled.
    /// - Parameter needs: Asked as each photo's turn comes, because another device may have read it by then.
    func read(_ toRead: [PHAsset], facesIn toCheck: [PHAsset], download: Bool, needs: @escaping @Sendable (String) async -> Needs) -> AsyncStream<Result> {
        AsyncStream { continuation in
            let work = Task(priority: .utility) {
                await withTaskGroup(of: (Job, Result).self) { group in
                    var (reading, checking) = (toRead.makeIterator(), toCheck.makeIterator())
                    func addNext(_ job: Job) {
                        guard !Task.isCancelled, let asset = job == .read ? reading.next() : checking.next() else { return }
                        group.addTask {
                            let needs = await needs(asset.localIdentifier)
                            return switch job {
                            case .read where needs.reading: (job, await read(asset, signs: needs.signs, download: download))
                            case .read: (job, needs.signs.isEmpty ? Result(id: asset.localIdentifier) : await findSigns(asset, needs.signs, download: download))
                            case .faces: (job, needs.faces ? await findFaces(asset, download: download) : Result(id: asset.localIdentifier))
                            }
                        }
                    }
                    for _ in 0..<Self.readsAtOnce { addNext(.read) }
                    for _ in 0..<Self.facesAtOnce { addNext(.faces) }
                    for await (job, result) in group {
                        // A photo interrupted by a pause isn't a failure. It gets its turn next time.
                        if !Task.isCancelled { continuation.yield(result) }
                        addNext(job)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    private func read(_ asset: PHAsset, signs: Set<Festival>, download: Bool) async -> Result {
        var result = Result(id: asset.localIdentifier)
        if let image = await PhotoLoader.image(asset, maxPixels: signs.isEmpty ? PhotoLoader.pixels : PhotoReader.signPixels, download: download).image {
            result.saved = await describe(PhotoLoader.shrink(image), id: result.id)
            if result.saved != nil, !signs.isEmpty {
                if let found = try? await reader.reader.signs(of: signs, in: image) { result.saved?.add(signs: found) } else { result.failed.signs = signs }
            }
        }
        result.failed.reading = result.saved == nil
        return result
    }

    /// Takes a tenth of a second or two, where reading the photo again would take a few.
    private func findSigns(_ asset: PHAsset, _ signs: Set<Festival>, download: Bool) async -> Result {
        var result = Result(id: asset.localIdentifier)
        if let image = await PhotoLoader.image(asset, maxPixels: PhotoReader.signPixels, download: download).image {
            result.signs = try? await reader.reader.signs(of: signs, in: image)
        }
        if result.signs == nil { result.failed.signs = signs }
        return result
    }

    private func findFaces(_ asset: PHAsset, download: Bool) async -> Result {
        var result = Result(id: asset.localIdentifier)
        guard let faceReader else { return result }
        if let image = await PhotoLoader.image(asset, maxPixels: FaceReader.pixels, download: download).image,
           let faces = try? await faceReader.faces(in: image) {
            result.faces = PhotoFaces(id: result.id, faces: faces)
        }
        result.failed.faces = result.faces == nil
        return result
    }

    private func describe(_ image: CGImage, id: String) async -> SavedReading? {
        // Not knowing isn't the same as nobody: other devices skip looking for faces when this says 0.
        guard let faces = try? await reader.reader.countFaces(image) else { return nil }
        let (outcome, _) = await reader.read(image)
        var saved = SavedReading(id: id, reading: nil, faces: faces)
        switch outcome.result {
        case .success(let reading): saved.reading = reading
        // These won't change however often we ask, so they're saved and not tried again.
        case .failure(let error) where [.blocked, .refused, .tooLarge].contains(error.failure): saved.failure = error.failure
        case .failure: return nil
        }
        return saved
    }
}
