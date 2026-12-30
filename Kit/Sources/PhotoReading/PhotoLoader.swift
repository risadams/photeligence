import CoreGraphics
import Foundation
@preconcurrency import Photos
import Synchronization

#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// What loading a photo gave us. `note` says why there's no image, or how the copy was found.
public struct LoadedPhoto: Sendable {
    public var image: CGImage?
    public var note: String?
    public static let downloaded = "downloaded"

    public init(image: CGImage?, note: String? = nil) {
        self.image = image
        self.note = note
    }
}

/// Gets a photo at the size the models read. Only ever reads from Photos.
public enum PhotoLoader {
    /// Above this the model uses the same number of tokens, so bigger images only cost time.
    public static let pixels = 512
    /// Below this, a preview is too small to read. Macs with "Optimize Mac Storage" keep 64-pixel ones.
    static let smallest = 256

    /// The best copy on this device. Goes to the owner's iCloud only when `download` is on.
    public static func image(_ asset: PHAsset, maxPixels: Int = pixels, download: Bool) async -> LoadedPhoto {
        let best = await request(asset, maxPixels: maxPixels, mode: .highQualityFormat, network: false)
        if let image = best.image { return LoadedPhoto(image: image) }
        let preview = await request(asset, maxPixels: maxPixels, mode: .fastFormat, network: false)
        if let image = preview.image, max(image.width, image.height) >= smallest {
            return LoadedPhoto(image: image, note: "small preview")
        }
        if download {
            let fetched = await request(asset, maxPixels: maxPixels, mode: .highQualityFormat, network: true)
            return LoadedPhoto(image: fetched.image, note: fetched.image == nil ? "iCloud download failed" : LoadedPhoto.downloaded)
        }
        if let image = preview.image { return LoadedPhoto(image: nil, note: "preview only \(max(image.width, image.height)) px") }
        return LoadedPhoto(image: nil, note: best.inCloud ? "only in iCloud" : "no copy found")
    }

    /// Whatever small copy is on hand, for comparing photos. Never downloads.
    public static func preview(_ asset: PHAsset) async -> CGImage? {
        if let image = await request(asset, maxPixels: Look.pixels, mode: .fastFormat, network: false).image { return image }
        // A photo that has only just arrived may not have a small copy yet. Then one is made from the big one, if that's here.
        return await request(asset, maxPixels: Look.pixels, mode: .highQualityFormat, network: false).image
    }

    /// The size the photo reader wants, from a bigger copy.
    public static func shrink(_ image: CGImage, to pixels: Int = pixels) -> CGImage {
        let scale = CGFloat(pixels) / CGFloat(max(image.width, image.height))
        guard scale < 1 else { return image }
        let size = CGSize(width: (CGFloat(image.width) * scale).rounded(), height: (CGFloat(image.height) * scale).rounded())
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(origin: .zero, size: size))
        return context.makeImage() ?? image
    }

    private struct Answer: Sendable {
        var image: CGImage?
        var inCloud = false
    }

    private static func request(
        _ asset: PHAsset, maxPixels: Int, mode: PHImageRequestOptionsDeliveryMode, network: Bool
    ) async -> Answer {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = network
        options.deliveryMode = mode
        options.resizeMode = .fast
        let size = CGSize(width: maxPixels, height: maxPixels)
        return await withCheckedContinuation { continuation in
            let once = Once(continuation)
            let id = PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: options) { image, info in
                once.resume(Answer(image: image.flatMap(upright), inCloud: (info?[PHImageResultIsInCloudKey] as? NSNumber)?.boolValue ?? false))
            }
            // A stalled download mustn't hang the whole run.
            DispatchQueue.global().asyncAfter(deadline: .now() + 30) {
                if once.resume(Answer()) { PHImageManager.default().cancelImageRequest(id) }
            }
        }
    }

    #if canImport(UIKit)
    /// `cgImage` ignores the rotation a UIImage carries, and a sideways photo reads badly.
    private static func upright(_ image: UIImage) -> CGImage? {
        guard image.imageOrientation != .up else { return image.cgImage }
        return UIGraphicsImageRenderer(size: image.size).image { _ in image.draw(at: .zero) }.cgImage
    }
    #else
    private static func upright(_ image: NSImage) -> CGImage? { image.cgImage(forProposedRect: nil, context: nil, hints: nil) }
    #endif

    /// Lets the callback and the timeout race without resuming twice.
    private final class Once: Sendable {
        private let slot: Mutex<CheckedContinuation<Answer, Never>?>
        init(_ continuation: CheckedContinuation<Answer, Never>) { slot = Mutex(continuation) }

        @discardableResult
        func resume(_ answer: Answer) -> Bool {
            let continuation = slot.withLock { held in
                defer { held = nil }
                return held
            }
            continuation?.resume(returning: answer)
            return continuation != nil
        }
    }
}
