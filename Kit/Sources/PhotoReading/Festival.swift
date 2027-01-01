import CoreGraphics
import Foundation
import Vision

/// Holidays the reading model has no word for. It calls a rangoli "a colorful pattern" and an Eid banner "text".
///
/// Two other things built into the system do better: Apple's list of what can be in a picture, and reading the writing.
/// On 176 test photos they found all 15 rangolis, where the model found none, and the holiday's name in 10, with no mistakes.
/// Nothing here goes by what people wear or whether they're praying. That says who someone may be, not what day it is.
public enum Festival: String, Sendable, CaseIterable {
    case hanukkah, diwali, lunarNewYear, eid

    /// What a photo with the holiday's name written in it gets tagged with.
    var name: String { self == .lunarNewYear ? "lunar new year" : rawValue }

    /// Apple's own names for what gives it away, and how sure to be. Lion dances don't score high, and the date has to fit too.
    var labels: [String: Float] {
        switch self {
        case .diwali: ["rangoli": 0.9]
        case .lunarNewYear: ["dragon_parade": 0.7, "red_envelope": 0.9]
        case .hanukkah, .eid: [:]
        }
    }

    /// Whether this writing says what day it is. Apple can't read Hebrew yet.
    func isWritten(in text: String) -> Bool {
        let pattern = switch self {
        case .hanukkah: #"\b(hann?uk|chann?uk)"#
        case .diwali: #"\b(diwali|divali|deepavali|dipawali)\b|दीपावली|दिवाली|दीवाली"#
        case .lunarNewYear: #"\b(lunar|chinese) new year|\byear of the (rat|ox|tiger|rabbit|dragon|snake|horse|goat|sheep|ram|monkey|rooster|dog|pig)\b|\bgong xi fa cai|\b(kung|gong) h[ae]y fat choy|\bchuc mung nam moi|新年|新春|春节|春節|恭喜发财|恭喜發財|恭賀新禧|설날|새해"#
        case .eid: #"\beid\b|عيد"#
        }
        // Accents off, because Vietnamese is written with or without them.
        let plain = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
        return [plain, text].contains { $0.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
    }
}

extension PhotoReader {
    /// Big enough to make out a banner at the back.
    public static let signPixels = 1024

    /// What in the picture gives these holidays away, as tags: "rangoli", or "eid" when it's written there. Only asked about
    /// photos from around then, which is what keeps a paper star in June from being a clue.
    public func signs(of festivals: Set<Festival>, in image: CGImage) async throws -> [String] {
        guard !festivals.isEmpty else { return [] }
        let asked = Festival.allCases.filter(festivals.contains)
        var found: [String] = []
        let wanted = asked.reduce(into: [:]) { $0.merge($1.labels) { one, _ in one } }
        if !wanted.isEmpty {
            found = try await Self.ready(ClassifyImageRequest()).perform(on: image)
                .filter { label in wanted[label.identifier].map { label.hasMinimumRecall(0.01, forPrecision: $0) } ?? false }
                .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }.sorted()
        }
        var reading = Self.ready(RecognizeTextRequest())
        reading.recognitionLevel = .accurate
        // Left to itself it only reads Latin letters.
        reading.automaticallyDetectsLanguage = true
        reading.usesLanguageCorrection = false
        let text = try await reading.perform(on: image).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
        return found + asked.filter { $0.isWritten(in: text) }.map(\.name)
    }

    /// The simulator can only run these on the CPU.
    static func ready<Request: VisionRequest>(_ request: Request) -> Request {
        #if targetEnvironment(simulator)
        var request = request
        for (stage, devices) in request.supportedComputeStageDevices {
            if let cpu = devices.first(where: { if case .cpu = $0 { true } else { false } }) { request.setComputeDevice(cpu, for: stage) }
        }
        return request
        #else
        return request
        #endif
    }
}
