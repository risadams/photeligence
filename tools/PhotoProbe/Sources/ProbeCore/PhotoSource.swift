import Foundation
import ImageIO
import PhotoReading
@preconcurrency import Photos

/// One photo to read.
public struct ProbeItem: Sendable {
    public var id: String
    public var date: Date?
    public var hasLocation: Bool
    public var load: @Sendable (_ maxPixels: Int) async -> LoadedPhoto
}

public struct ProbeSet: Sendable {
    /// Photos in the whole library or folder, not only the sample.
    public var total: Int
    public var items: [ProbeItem]
}

public enum Sampling {
    /// Evenly spaced positions, so a sample covers every year and not just the newest.
    public static func spread(total: Int, limit: Int) -> [Int] {
        guard total > 0, limit > 0 else { return [] }
        guard limit < total else { return Array(0..<total) }
        let step = Double(total) / Double(limit)
        return (0..<limit).map { Int((Double($0) + 0.5) * step) }
    }
}

public enum FolderSource {
    static let types: Set<String> = ["jpg", "jpeg", "png", "heic", "tif", "tiff"]

    public static func load(_ folder: URL, limit: Int) throws -> ProbeSet {
        let files = try FileManager.default
            .contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { types.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let items = Sampling.spread(total: files.count, limit: limit).map { index in
            let url = files[index]
            return ProbeItem(id: url.lastPathComponent, date: nil, hasLocation: false) { maxPixels in
                LoadedPhoto(image: thumbnail(url, maxPixels: maxPixels))
            }
        }
        return ProbeSet(total: files.count, items: items)
    }

    static func thumbnail(_ url: URL, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// Reads the Photos library. This type never asks for a change, so it can't alter anything.
public enum LibrarySource {
    public static func authorize() async -> Bool {
        // PhotoKit has no read-only level; reading needs the readWrite one.
        await PHPhotoLibrary.requestAuthorization(for: .readWrite) == .authorized
    }

    /// `cameraOnly` keeps photos that have a location, which leaves out most saved images.
    public static func load(limit: Int, cameraOnly: Bool, download: Bool) -> ProbeSet {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let all = PHAsset.fetchAssets(with: .image, options: options)
        var assets: [PHAsset] = []
        all.enumerateObjects { asset, _, _ in
            if !cameraOnly || asset.location != nil { assets.append(asset) }
        }
        let items = Sampling.spread(total: assets.count, limit: limit).map { index in
            let asset = assets[index]
            return ProbeItem(id: asset.localIdentifier, date: asset.creationDate, hasLocation: asset.location != nil) { maxPixels in
                await PhotoLoader.image(asset, maxPixels: maxPixels, download: download)
            }
        }
        return ProbeSet(total: all.count, items: items)
    }
}
