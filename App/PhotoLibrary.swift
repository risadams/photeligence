import Albums
import Foundation
@preconcurrency import Photos
import Synchronization

/// Everything the app does with Photos. Nothing here edits or deletes a photo.
enum PhotoLibrary {
    enum Access { case notAsked, full, limited, denied }

    static var access: Access { map(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }

    static func ask() async -> Access { map(await PHPhotoLibrary.requestAuthorization(for: .readWrite)) }

    private static func map(_ status: PHAuthorizationStatus) -> Access {
        switch status {
        case .notDetermined: .notAsked
        case .authorized: .full
        case .limited: .limited
        default: .denied
        }
    }

    /// Photos only, oldest first. Hidden ones are left out.
    static func allPhotos() -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let result = PHAsset.fetchAssets(with: .image, options: options)
        return result.objects(at: IndexSet(integersIn: 0..<result.count))
    }

    static func asset(_ id: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
    }

    enum Problem: LocalizedError {
        case notCreated, noPhotosLeft, albumGone, albumChanged

        var errorDescription: String? {
            switch self {
            case .notCreated: "Photos didn't create the album. Nothing was changed."
            case .noPhotosLeft: "Those photos aren't in your library any more."
            case .albumGone: "That album isn't in Photos any more."
            case .albumChanged: "You've changed this album in Photos since, so I've left it alone. You can delete it there."
            }
        }
    }

    /// Makes an album and puts the photos in it, in one step. If either part fails, neither happens.
    static func createAlbum(named title: String, with ids: [String]) async throws -> String {
        let album = Mutex<String?>(nil)
        guard photos(ids).count > 0 else { throw Problem.noPhotosLeft }
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
            request.addAssets(photos(ids))
            album.withLock { $0 = request.placeholderForCreatedAssetCollection.localIdentifier }
        }
        guard let id = album.withLock({ $0 }) else { throw Problem.notCreated }
        return id
    }

    static func add(_ ids: [String], toAlbum album: String) async throws {
        guard let collection = collection(album) else { throw Problem.albumGone }
        guard photos(ids).count > 0 else { throw Problem.noPhotosLeft }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest(for: collection)?.addAssets(photos(ids))
        }
    }

    /// Undo for `add`. Takes photos out of the album. They stay in the library.
    static func take(_ ids: [String], outOfAlbum album: String) async throws {
        guard let collection = collection(album) else { throw Problem.albumGone }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest(for: collection)?.removeAssets(photos(ids))
        }
    }

    /// Undo for `createAlbum`. Only removes an album that still holds exactly what the app put in it.
    static func removeAlbum(_ album: String, holding ids: Set<String>) async throws {
        guard let collection = collection(album) else { throw Problem.albumGone }
        guard contents(ofAlbum: album) == ids else { throw Problem.albumChanged }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.deleteAssetCollections([collection] as NSArray)
        }
    }

    /// An album's photos, oldest first.
    static func photos(inAlbum album: String) -> [String] {
        guard let collection = collection(album) else { return [] }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let result = PHAsset.fetchAssets(in: collection, options: options)
        return result.objects(at: IndexSet(integersIn: 0..<result.count)).map(\.localIdentifier)
    }

    static func contents(ofAlbum album: String) -> Set<String> {
        guard let collection = collection(album) else { return [] }
        let result = PHAsset.fetchAssets(in: collection, options: nil)
        return Set(result.objects(at: IndexSet(integersIn: 0..<result.count)).map(\.localIdentifier))
    }

    // MARK: iCloud IDs. Slow, so ask for many at once and never on the main thread.

    static func cloudIDs(for local: [String]) -> [String: String] {
        PHPhotoLibrary.shared().cloudIdentifierMappings(forLocalIdentifiers: local).compactMapValues { try? $0.get().archivalStringValue }
    }

    static func localIDs(for cloud: Set<String>) -> [String: [String]] {
        let wanted = Dictionary(uniqueKeysWithValues: cloud.compactMap { id in PHCloudIdentifier(archivalStringValue: id).map { (id, $0) } })
        let found = PHPhotoLibrary.shared().localIdentifierMappings(for: Array(wanted.values))
        return wanted.compactMapValues { id in
            switch found[id] {
            case .success(let local): return [local]
            case .failure(let error as PHPhotosError) where error.code == .multipleIdentifiersFound:
                return error.userInfo[PHLocalIdentifiersErrorKey] as? [String]
            default: return nil
            }
        }
    }

    /// Leaves out photos deleted since they were suggested.
    static func stillThere(_ ids: [String]) -> [String] {
        let result = photos(ids)
        return result.objects(at: IndexSet(integersIn: 0..<result.count)).map(\.localIdentifier)
    }

    static func albumExists(_ album: String) -> Bool { collection(album) != nil }

    /// What there is to know about photos when choosing between them. Slow, so never on the main thread.
    static func facts(about ids: [String]) -> [String: Lookalikes.Facts] {
        let result = photos(ids)
        return result.objects(at: IndexSet(integersIn: 0..<result.count)).reduce(into: [:]) { all, asset in
            let albums = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
            all[asset.localIdentifier] = .init(
                width: asset.pixelWidth, height: asset.pixelHeight, isFavorite: asset.isFavorite, isLive: asset.mediaSubtypes.contains(.photoLive),
                isEdited: asset.hasAdjustments, albums: albums.objects(at: IndexSet(integersIn: 0..<albums.count)).compactMap(\.localizedTitle))
        }
    }

    private static func collection(_ id: String) -> PHAssetCollection? {
        PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
    }

    private static func photos(_ ids: [String]) -> PHFetchResult<PHAsset> {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        return PHAsset.fetchAssets(withLocalIdentifiers: ids, options: options)
    }
}

/// Tells the app when the library changes, on this device or through iCloud.
final class LibraryWatcher: NSObject, PHPhotoLibraryChangeObserver, Sendable {
    private let changed: @Sendable () -> Void

    init(changed: @escaping @Sendable () -> Void) {
        self.changed = changed
        super.init()
        PHPhotoLibrary.shared().register(self)
    }

    deinit { PHPhotoLibrary.shared().unregisterChangeObserver(self) }

    func photoLibraryDidChange(_ changeInstance: PHChange) { changed() }
}
