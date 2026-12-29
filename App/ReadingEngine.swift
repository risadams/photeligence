import Albums
import Foundation
import PhotoReading
@preconcurrency import Photos

/// Reads photos two at a time. The model mostly works on one, and the second loads meanwhile.
struct ReadingEngine: Sendable {
    struct Result: Sendable {
        var id: String
        /// Nil if the photo couldn't be read this time, for a reason that may pass.
        var saved: SavedReading?
        /// Another device read it while it was waiting its turn.
        var isKnown = false
    }

    let reader: CheckedReader

    init() async throws { reader = try await CheckedReader() }

    /// Stops when the task that's reading the stream is cancelled.
    func read(_ assets: [PHAsset], download: Bool, isKnown: @escaping @Sendable (String) async -> Bool) -> AsyncStream<Result> {
        AsyncStream { continuation in
            let work = Task(priority: .utility) {
                await withTaskGroup(of: Result.self) { group in
                    var waiting = assets.makeIterator()
                    func addNext() {
                        guard !Task.isCancelled, let asset = waiting.next() else { return }
                        group.addTask {
                            let id = asset.localIdentifier
                            if await isKnown(id) { return Result(id: id, isKnown: true) }
                            return Result(id: id, saved: await read(asset, download: download))
                        }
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

    private func read(_ asset: PHAsset, download: Bool) async -> SavedReading? {
        guard let image = await PhotoLoader.image(asset, download: download).image else { return nil }
        let faces = await reader.reader.countFaces(image)
        let (outcome, _) = await reader.read(image)
        var saved = SavedReading(id: asset.localIdentifier, reading: nil, faces: faces)
        switch outcome.result {
        case .success(let reading): saved.reading = reading
        // These won't change however often we ask, so they're saved and not tried again.
        case .failure(let error) where [.blocked, .refused, .tooLarge].contains(error.failure): saved.failure = error.failure
        case .failure: return nil
        }
        return saved
    }
}
