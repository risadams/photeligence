import CoreGraphics
import Foundation
import FoundationModels
import Vision

/// What the model says about one photo.
///
/// Activity, scene and occasion are separate fields on purpose. With one mixed list of
/// tags the model names objects and skips what people are doing, which is what albums need.
@Generable
public struct PhotoReading: Codable, Sendable, Equatable {
    @Guide(description: "One plain sentence saying what the photo shows, under 20 words")
    public var caption: String

    @Guide(description: "photo from a camera, screenshot of a screen, document such as a receipt or page of text, or artwork such as a drawing")
    public var kind: Kind

    @Guide(description: "Who is visible in the picture: people, animals only, or nobody")
    public var subject: Subject

    @Guide(description: "What people or animals are clearly doing. Use none if they're only posing, standing or sitting.", .maximumCount(2))
    public var activities: [Activity]

    @Guide(description: "The kind of place. Use other if it isn't clear.")
    public var scene: PlaceKind

    @Guide(description: "The occasion, only if decorations, costumes or a cake show it. Usually none.")
    public var occasion: Occasion

    @Guide(description: "The main animals, objects or food, one or two words each", .maximumCount(4))
    public var things: [String]

    public init(
        caption: String, kind: Kind, subject: Subject, activities: [Activity], scene: PlaceKind, occasion: Occasion, things: [String]
    ) {
        self.caption = caption
        self.kind = kind
        self.subject = subject
        self.activities = activities
        self.scene = scene
        self.occasion = occasion
        self.things = things
    }

    @Generable
    public enum Subject: String, Codable, Sendable, CaseIterable {
        case people, animals, nobody
    }

    @Generable
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case photo, screenshot, document, artwork
    }
}

// Fixed lists, because albums need the same word every time. Left to choose its own words,
// the model used 170 of 237 tags only once on a real library. Each list has a way to say
// "nothing fits", which never becomes a tag.

@Generable
public enum Activity: String, Codable, Sendable, CaseIterable {
    case hiking, walking, running, swimming, cycling, camping, boating, fishing, skiing, sledding, climbing
    case sports, playing, gaming, cooking, eating, drinking, celebrating, performing, dancing, reading
    case sleeping, driving, riding, shopping, gardening, crafting, working
    case none
}

@Generable
public enum PlaceKind: String, Codable, Sendable, CaseIterable {
    case beach, water, mountains, forest, park, yard, snow, desert, street, road, building
    case home, restaurant, store, stage, school, office, museum, hospital, vehicle, stadium
    case other
}

@Generable
public enum Occasion: String, Codable, Sendable, CaseIterable {
    case christmas, halloween, easter, birthday, wedding, graduation, party, parade
    case none
}

extension PhotoReading {
    /// Lowercases, removes repeats, and drops every activity when nobody is in the picture.
    ///
    /// Asked about an empty landscape, the model invents an activity ("flying", "driving"),
    /// and rewording the prompt made that worse, so it's settled here instead.
    /// "Celebrating" goes too: the model uses it for any cheerful photo, and `occasion` covers
    /// the real ones. It stays in the list so the model doesn't reach for another word.
    public func tidied() -> PhotoReading {
        var copy = self
        var seen = Set<Activity>()
        copy.activities = subject == .nobody ? [] : activities.filter { $0 != .none && $0 != .celebrating && seen.insert($0).inserted }
        var words = Set<String>()
        copy.things = things
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty && words.insert($0).inserted }
        return copy
    }

    public var activityTags: [String] { activities.map(\.rawValue) }
    public var sceneTags: [String] { scene == .other ? [] : [scene.rawValue] }
    public var occasionTags: [String] { occasion == .none ? [] : [occasion.rawValue] }

    /// Everything the owner would see as a tag.
    public var tags: [String] { activityTags + sceneTags + occasionTags + things }
}

/// Why a photo couldn't be read. Kept coarse so the report can count them.
public enum ReadFailure: String, Codable, Sendable, CaseIterable {
    case blocked, refused, rateLimited, tooLarge, timedOut, noLocalImage, other
}

public struct ReadOutcome: Sendable {
    public var result: Result<PhotoReading, ReadError>
    public var seconds: Double
    public var inputTokens: Int
    public var outputTokens: Int
}

public struct ReadError: Error, Sendable {
    public var failure: ReadFailure
    public var detail: String
}

/// Reads photos with the model built into the OS. Nothing leaves the machine.
public struct PhotoReader: Sendable {
    static let instructions = """
        You tag photos so their owner can sort them into albums. \
        Describe only what you can see. Don't name people or guess who they are. \
        Don't guess a town or country.
        """

    public init() {}

    /// Nil when the model is ready, otherwise a plain reason.
    public enum Readiness: Sendable, Equatable {
        case ready, unsupportedDevice, turnedOff, downloading, unavailable
    }

    public static var readiness: Readiness {
        switch SystemLanguageModel.default.availability {
        case .available: .ready
        case .unavailable(.deviceNotEligible): .unsupportedDevice
        case .unavailable(.appleIntelligenceNotEnabled): .turnedOff
        case .unavailable(.modelNotReady): .downloading
        case .unavailable: .unavailable
        }
    }

    public static func problem() -> String? {
        switch readiness {
        case .ready: nil
        case .unsupportedDevice: "This Mac can't run Apple Intelligence."
        case .turnedOff: "Apple Intelligence is off. Turn it on in System Settings."
        case .downloading: "The model is still downloading. Try again later."
        case .unavailable: "The built-in model isn't available."
        }
    }

    public func read(_ image: CGImage) async -> ReadOutcome {
        let clock = ContinuousClock()
        let start = clock.now
        var attempt = 0
        while true {
            // A fresh session each time, so one photo can't colour the next.
            let session = LanguageModelSession(instructions: Self.instructions)
            do {
                let response = try await session.respond(
                    generating: PhotoReading.self,
                    options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 400)
                ) {
                    "Tag this photo."
                    Attachment(image)
                }
                return ReadOutcome(
                    result: .success(response.content.tidied()),
                    seconds: (clock.now - start).seconds,
                    inputTokens: response.usage.input.totalTokenCount,
                    outputTokens: response.usage.output.totalTokenCount)
            } catch {
                let failure = Self.classify(error)
                attempt += 1
                if failure == .rateLimited, attempt < 4, !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(2 * attempt))
                    continue
                }
                return ReadOutcome(
                    result: .failure(ReadError(failure: failure, detail: String(describing: error))),
                    seconds: (clock.now - start).seconds, inputTokens: 0, outputTokens: 0)
            }
        }
    }

    static func classify(_ error: any Error) -> ReadFailure {
        guard let error = error as? LanguageModelError else { return .other }
        return switch error {
        case .guardrailViolation: .blocked
        case .refusal: .refused
        case .rateLimited: .rateLimited
        case .contextSizeExceeded: .tooLarge
        case .timeout: .timedOut
        default: .other
        }
    }

    /// Labels from Apple's Vision classifier. Unlike the language model it reports a real
    /// confidence, so it can act as a second opinion on what the model says.
    public func classify(_ image: CGImage) async -> [String] {
        let labels = (try? await ClassifyImageRequest().perform(on: image)) ?? []
        return labels.filter { $0.hasMinimumRecall(0.01, forPrecision: 0.9) }
            .sorted { $0.confidence > $1.confidence }
            .prefix(6)
            .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
    }

    /// Counts faces. Vision can find a face but has no request that says whose it is.
    public func countFaces(_ image: CGImage) async throws -> Int {
        var request = DetectFaceRectanglesRequest()
        #if targetEnvironment(simulator)
        // The simulator can only run this on the CPU.
        for (stage, devices) in request.supportedComputeStageDevices {
            if let cpu = devices.first(where: { if case .cpu = $0 { true } else { false } }) { request.setComputeDevice(cpu, for: stage) }
        }
        #endif
        return try await request.perform(on: image).count
    }
}

extension Duration {
    public var seconds: Double {
        let (s, atto) = components
        return Double(s) + Double(atto) / 1e18
    }
}
