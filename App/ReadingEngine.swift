import Albums
import Faces
import Foundation
import PhotoReading
@preconcurrency import Photos

/// Reads photos two at a time. The model mostly works on one, and the second loads meanwhile.
struct ReadingEngine: Sendable {
    /// What's still to be done with a photo.
    struct Needs: Sendable {
        var reading: Bool
        var faces: Bool
        var isNothing: Bool { !reading && !faces }
    }

    struct Result: Sendable {
        var id: String
        var saved: SavedReading?
        var faces: PhotoFaces?
        /// Something couldn't be done this time, for a reason that may pass.
        var failed = false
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
    func read(_ assets: [PHAsset], download: Bool, needs: @escaping @Sendable (String) async -> Needs) -> AsyncStream<Result> {
        AsyncStream { continuation in
            let work = Task(priority: .utility) {
                await withTaskGroup(of: Result.self) { group in
                    var waiting = assets.makeIterator()
                    func addNext() {
                        guard !Task.isCancelled, let asset = waiting.next() else { return }
                        group.addTask { await read(asset, download: download, needs: await needs(asset.localIdentifier)) }
                    }
                    for _ in 0..<2 { addNext() }
                    for await result in group {
                        // A photo interrupted by a pause isn't a failure. It gets read next time.
                        if !Task.isCancelled { continuation.yield(result) }
                        addNext()
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    private func read(_ asset: PHAsset, download: Bool, needs: Needs) async -> Result {
        var result = Result(id: asset.localIdentifier)
        guard !needs.isNothing else { return result }
        // Loaded once, at the bigger size, when both jobs need it. It may have to come from iCloud.
        let pixels = needs.faces ? FaceReader.pixels : PhotoLoader.pixels
        guard let image = await PhotoLoader.image(asset, maxPixels: pixels, download: download).image else {
            result.failed = true
            return result
        }
        if needs.faces, let faceReader {
            if let faces = try? await faceReader.faces(in: image) {
                result.faces = PhotoFaces(id: result.id, faces: faces)
            } else {
                result.failed = true
            }
        }
        if needs.reading {
            result.saved = await describe(PhotoLoader.shrink(image), id: result.id)
            if result.saved == nil { result.failed = true }
        }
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
