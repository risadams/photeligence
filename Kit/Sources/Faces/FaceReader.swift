import CoreGraphics
import CoreML
import CoreVideo
import Foundation
import Vision

/// 512 numbers that are close together for the same person. One byte each, which loses nothing that matters.
public struct FacePrint: Codable, Sendable, Equatable {
    public static let length = 512
    let bytes: Data

    init?(_ values: [Float]) {
        guard values.count == Self.length else { return nil }
        let size = values.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard size > 0, size.isFinite else { return nil }
        // Entries of a unit vector this long are nearly all under a quarter.
        bytes = Data(values.map { UInt8(bitPattern: Int8(max(-127, min(127, ($0 / size * 508).rounded())))) })
    }

    /// Unit length, ready to compare.
    public var values: [Float] {
        let raw = bytes.map { Float(Int8(bitPattern: $0)) }
        let size = raw.reduce(0) { $0 + $1 * $1 }.squareRoot()
        return size > 0 ? raw.map { $0 / size } : raw
    }
}

public struct FoundFace: Codable, Sendable, Equatable {
    /// Fractions of the photo, from its top left.
    public var box: CGRect
    /// Apple's 0 to 1 score for how clear the face is.
    public var quality: Float
    public var print: FacePrint
}

extension VNImageBasedRequest {
    /// The simulator can only run these on the CPU. Real devices choose for themselves.
    fileprivate func ready() throws -> Self {
        #if targetEnvironment(simulator)
        for (stage, devices) in try supportedComputeStageDevices {
            if let cpu = devices.first(where: { if case .cpu = $0 { true } else { false } }) { setComputeDevice(cpu, for: stage) }
        }
        #endif
        return self
    }
}

/// Finds faces with Apple's Vision, then describes each one with AuraFace.
public actor FaceReader {
    /// Smaller than this, in pixels, there's too little face to go on.
    static let smallest: CGFloat = 36
    /// How far, on average, a face's points may be from the template, in the 112 pixels of a lined-up picture. Of 1,855
    /// real faces 98% are within this. If points are in the wrong places, everyone starts to look alike and strangers
    /// would be grouped together, so it's better to skip the face.
    static let mostMisfit: CGFloat = 7
    /// Faces need more detail than the photo reader does: in a group shot each is a small part of the picture.
    public static let pixels = 1280

    private let model: MLModel

    public init() async throws { try await self.init(model: Self.bundledModel()) }

    /// For measuring other versions of the model.
    public init(model url: URL) async throws {
        let isCompiled = url.pathExtension == "mlmodelc"
        let compiled = isCompiled ? url : try await MLModel.compileModel(at: url)
        defer { if !isCompiled { try? FileManager.default.removeItem(at: compiled) } }
        model = try await MLModel.load(contentsOf: compiled, configuration: MLModelConfiguration())
    }

    private static func bundledModel() throws -> URL {
        // The package copies the model as it is, so it gets compiled when loaded. A compiled one is used if there is one.
        guard let url = Bundle.module.url(forResource: "auraface", withExtension: "mlmodelc")
            ?? Bundle.module.url(forResource: "auraface", withExtension: "mlpackage") else { throw CocoaError(.fileNoSuchFile) }
        return url
    }

    /// Every face clear enough to compare, biggest first.
    public func faces(in image: CGImage) async throws -> [FoundFace] {
        let handler = VNImageRequestHandler(cgImage: image)
        let find = VNDetectFaceRectanglesRequest()
        try handler.perform([find.ready()])
        guard let boxes = find.results, !boxes.isEmpty else { return [] }
        let (landmarks, quality) = (VNDetectFaceLandmarksRequest(), VNDetectFaceCaptureQualityRequest())
        landmarks.inputFaceObservations = boxes
        try handler.perform([landmarks.ready()])
        let faces = landmarks.results ?? []
        quality.inputFaceObservations = faces
        try handler.perform([quality.ready()])
        // This gives the same faces back, in order, but with their landmarks blanked. Only the scores are any use.
        let scores = (quality.results ?? []).map { $0.faceCaptureQuality ?? 0 }
        let size = CGSize(width: image.width, height: image.height)
        var found: [FoundFace] = []
        for (index, face) in faces.enumerated() {
            // Vision counts from the bottom of the picture.
            let from = face.boundingBox
            let box = CGRect(x: from.minX, y: 1 - from.maxY, width: from.width, height: from.height)
            guard min(box.width * size.width, box.height * size.height) >= Self.smallest, let points = Self.points(face, size),
                  let move = Self.transform(from: points), Self.misfit(points, move) <= Self.mostMisfit,
                  let aligned = Self.align(image, move), let print = try describe(aligned) else { continue }
            found.append(FoundFace(box: box, quality: index < scores.count ? scores[index] : 0, print: print))
        }
        return found.sorted { $0.box.width * $0.box.height > $1.box.width * $1.box.height }
    }

    private func describe(_ face: CVPixelBuffer) throws -> FacePrint? {
        let input = try MLDictionaryFeatureProvider(dictionary: ["face": MLFeatureValue(pixelBuffer: face)])
        let output = try model.prediction(from: input)
        guard let values = output.featureValue(for: "print")?.multiArrayValue else { return nil }
        return FacePrint(MLShapedArray<Float>(values).scalars.map { $0 })
    }

    // MARK: Lining up

    /// Where the model expects the eyes, nose and corners of the mouth, in a 112 by 112 picture.
    static let template = [CGPoint(x: 38.2946, y: 51.6963), CGPoint(x: 73.5318, y: 51.5014), CGPoint(x: 56.0252, y: 71.7366),
                           CGPoint(x: 41.5493, y: 92.3655), CGPoint(x: 70.7299, y: 92.2041)]

    /// The same five points on a found face, in pixels from the top left.
    private static func points(_ face: VNFaceObservation, _ size: CGSize) -> [CGPoint]? {
        #if targetEnvironment(simulator)
        // The simulator finds faces but puts their eyes and mouths in the wrong places. The usual places are near enough for testing.
        let box = face.boundingBox
        return [(0.317, 0.282), (0.683, 0.272), (0.507, 0.496), (0.354, 0.692), (0.670, 0.683)].map { x, y in
            CGPoint(x: (box.minX + x * box.width) * size.width, y: (1 - box.maxY + y * box.height) * size.height)
        }
        #else
        guard let marks = face.landmarks, let leftEye = marks.leftEye, let rightEye = marks.rightEye,
              let lips = marks.outerLips, let crest = marks.noseCrest else { return nil }
        func pixels(_ region: VNFaceLandmarkRegion2D) -> [CGPoint] {
            region.pointsInImage(imageSize: size).map { CGPoint(x: $0.x, y: size.height - $0.y) }
        }
        func middle(_ region: VNFaceLandmarkRegion2D) -> CGPoint {
            let points = pixels(region)
            let count = CGFloat(max(points.count, 1))
            return CGPoint(x: points.reduce(0) { $0 + $1.x } / count, y: points.reduce(0) { $0 + $1.y } / count)
        }
        var eyes = [middle(leftEye), middle(rightEye)]
        let across = CGVector(dx: eyes[1].x - eyes[0].x, dy: eyes[1].y - eyes[0].y)
        let mouth = pixels(lips)
        // The corners are the lip points furthest out along the line between the eyes, so a tilted head still works.
        func along(_ point: CGPoint) -> CGFloat { point.x * across.dx + point.y * across.dy }
        guard var from = mouth.min(by: { along($0) < along($1) }), var to = mouth.max(by: { along($0) < along($1) }) else { return nil }
        let down = CGVector(dx: (from.x + to.x) / 2 - eyes[0].x, dy: (from.y + to.y) / 2 - eyes[0].y)
        // The crest runs down the nose and ends with the tip between the two nostrils. Their middle is the tip.
        let nose = pixels(crest)
            .sorted { $0.x * down.dx + $0.y * down.dy > $1.x * down.dx + $1.y * down.dy }.prefix(3)
        guard nose.count == 3 else { return nil }
        let tip = CGPoint(x: nose.reduce(0) { $0 + $1.x } / 3, y: nose.reduce(0) { $0 + $1.y } / 3)
        // With the mouth below, the first eye should be the one on the picture's left.
        if across.dx * down.dy - across.dy * down.dx < 0 {
            eyes.swapAt(0, 1)
            swap(&from, &to)
        }
        return [eyes[0], eyes[1], tip, from, to]
        #endif
    }

    static func misfit(_ points: [CGPoint], _ move: CGAffineTransform) -> CGFloat {
        let off = zip(points, template).map { point, spot in
            let moved = point.applying(move)
            return (moved.x - spot.x) * (moved.x - spot.x) + (moved.y - spot.y) * (moved.y - spot.y)
        }
        return (off.reduce(0, +) / CGFloat(off.count)).squareRoot()
    }

    /// The best turn, zoom and shift that puts `points` on the template. No stretching, which would change the face.
    static func transform(from points: [CGPoint]) -> CGAffineTransform? {
        let count = CGFloat(points.count)
        func centre(_ all: [CGPoint]) -> CGPoint { CGPoint(x: all.reduce(0) { $0 + $1.x } / count, y: all.reduce(0) { $0 + $1.y } / count) }
        let (from, to) = (centre(points), centre(template))
        var (real, imaginary, spread) = (CGFloat(0), CGFloat(0), CGFloat(0))
        for (p, t) in zip(points, template) {
            let (px, py, tx, ty) = (p.x - from.x, p.y - from.y, t.x - to.x, t.y - to.y)
            real += px * tx + py * ty
            imaginary += px * ty - py * tx
            spread += px * px + py * py
        }
        guard spread > 0 else { return nil }
        let (a, b) = (real / spread, imaginary / spread)
        return CGAffineTransform(a: a, b: b, c: -b, d: a, tx: to.x - a * from.x + b * from.y, ty: to.y - b * from.x - a * from.y)
    }

    private static func align(_ image: CGImage, _ move: CGAffineTransform) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 112, 112, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer), width: 112, height: 112, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.interpolationQuality = .high
        // Core Graphics counts from the bottom. Flip once for the picture as a whole and once for the photo in it.
        context.translateBy(x: 0, y: 112)
        context.scaleBy(x: 1, y: -1)
        context.concatenate(move)
        context.translateBy(x: 0, y: CGFloat(image.height))
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return buffer
    }
}
