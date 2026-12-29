import CoreGraphics
import CoreML
import Foundation
import Vision

/// A second opinion on activities, from the image half of SigLIP 2 (see Kit/Model/convert.py).
///
/// The built-in model finds activities well but also invents them. On 124 labelled photos,
/// keeping only the ones both models see raised the share of right tags from 62% to 95%.
public actor ActivityChecker {
    /// How likely an activity has to look before it counts as agreement.
    static let cutOff = 0.2

    struct Phrases: Decodable, Sendable {
        struct Phrase: Decodable, Sendable {
            /// Nil for the phrases that mean "no activity here".
            var activity: String?
            var vector: [Float]
        }
        var scale: Float
        var phrases: [Phrase]
    }

    nonisolated let phrases: Phrases
    private let model: MLModel

    public init() async throws {
        guard let list = Bundle.module.url(forResource: "activities", withExtension: "json") else { throw CocoaError(.fileNoSuchFile) }
        phrases = try JSONDecoder().decode(Phrases.self, from: Data(contentsOf: list))
        // Xcode compiles the model while building. `swift build` only copies it.
        if let compiled = Bundle.module.url(forResource: "siglip2", withExtension: "mlmodelc") {
            model = try await MLModel.load(contentsOf: compiled, configuration: MLModelConfiguration())
        } else if let package = Bundle.module.url(forResource: "siglip2", withExtension: "mlpackage") {
            let compiled = try await MLModel.compileModel(at: package)
            defer { try? FileManager.default.removeItem(at: compiled) }
            model = try await MLModel.load(contentsOf: compiled, configuration: MLModelConfiguration())
        } else {
            throw CocoaError(.fileNoSuchFile)
        }
    }

    /// The activities this model sees, with how likely each one is.
    public func activities(in image: CGImage) throws -> [Activity: Double] {
        // The model was trained on pictures squeezed to a square, not cropped.
        let input = try MLFeatureValue(
            cgImage: image, pixelsWide: 224, pixelsHigh: 224, pixelFormatType: kCVPixelFormatType_32BGRA,
            options: [.cropAndScale: VNImageCropAndScaleOption.scaleFill.rawValue])
        let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["image": input]))
        guard let vector = output.featureValue(for: "vector")?.shapedArrayValue(of: Float16.self)?.scalars else {
            throw CocoaError(.coderInvalidValue)
        }
        let photo = vector.map(Float.init)
        let shares = Self.shares(phrases.phrases.map { phrase in
            phrases.scale * zip(photo, phrase.vector).reduce(0) { $0 + $1.0 * $1.1 }
        })
        var result: [Activity: Double] = [:]
        for (phrase, share) in zip(phrases.phrases, shares) {
            if let activity = phrase.activity.flatMap(Activity.init(rawValue:)) { result[activity] = share }
        }
        return result
    }

    /// Turns raw scores into shares that add up to 1.
    static func shares(_ scores: [Float]) -> [Double] {
        guard let top = scores.max() else { return [] }
        let raised = scores.map { exp(Double($0 - top)) }
        let total = raised.reduce(0, +)
        return raised.map { $0 / total }
    }

    /// Splits what the built-in model said into what both models see, and what only it saw.
    static func agree(_ claimed: [Activity], _ seen: [Activity: Double]) -> (kept: [Activity], dropped: [Activity]) {
        let top = Set(seen.filter { $0.value >= cutOff }.sorted { $0.value > $1.value }.prefix(2).map(\.key))
        return (claimed.filter(top.contains), claimed.filter { !top.contains($0) })
    }
}

/// Reads a photo with the built-in model, and keeps only the activities SigLIP 2 sees too.
public struct CheckedReader: Sendable {
    public let reader = PhotoReader()
    let checker: ActivityChecker

    public init() async throws { checker = try await ActivityChecker() }

    public func read(_ image: CGImage) async -> (outcome: ReadOutcome, dropped: [Activity]) {
        var outcome = await reader.read(image)
        guard case .success(var reading) = outcome.result, !reading.activities.isEmpty else { return (outcome, []) }
        // If the check itself fails, drop the claims: a missing tag beats a wrong one.
        let seen = (try? await checker.activities(in: image)) ?? [:]
        let (kept, dropped) = ActivityChecker.agree(reading.activities, seen)
        reading.activities = kept
        outcome.result = .success(reading)
        return (outcome, dropped)
    }
}
