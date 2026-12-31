import Photos
import SwiftUI

/// A photo from Photos, filling whatever space it's given, or all of it inside that space.
struct AssetImage: View {
    var id: String
    var points: CGFloat
    var isWhole = false
    /// How round the corners of a whole photo are, and where it sits when its shape isn't that of the space.
    var corner: CGFloat = 0
    var anchor = Alignment.center

    @Environment(LibraryModel.self) private var library
    @Environment(\.displayScale) private var scale
    @State private var image: Image?

    var body: some View {
        (isWhole ? Color.clear : .paperDeep)
            .overlay(alignment: anchor) { if let image { image.resizable().aspectRatio(contentMode: isWhole ? .fit : .fill).clipShape(.rect(cornerRadius: corner)) } }
            .clipped()
            .accessibilityHidden(true)
            .task(id: id) {
                image = nil
                for await next in Self.images(id, pixels: points * scale, isWhole: isWhole, download: library.downloads) { image = next }
            }
    }

    /// A quick blurry one first, then a sharp one.
    /// Not tied to the main thread: otherwise Swift stops the app if Photos ever answers on another one.
    private nonisolated static func images(_ id: String, pixels: CGFloat, isWhole: Bool, download: Bool) -> AsyncStream<Image> {
        AsyncStream { continuation in
            guard let asset = PhotoLibrary.asset(id) else { return continuation.finish() }
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.isNetworkAccessAllowed = download
            let request = PHImageManager.default().requestImage(
                for: asset, targetSize: CGSize(width: pixels, height: pixels), contentMode: isWhole ? .aspectFit : .aspectFill, options: options
            ) { found, info in
                #if canImport(UIKit)
                if let found { continuation.yield(Image(uiImage: found)) }
                #else
                if let found { continuation.yield(Image(nsImage: found)) }
                #endif
                if (info?[PHImageResultIsDegradedKey] as? NSNumber)?.boolValue != true { continuation.finish() }
            }
            continuation.onTermination = { reason in
                if case .cancelled = reason { PHImageManager.default().cancelImageRequest(request) }
            }
        }
    }
}
