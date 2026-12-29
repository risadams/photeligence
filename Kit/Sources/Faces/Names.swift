import Foundation

/// A face from a contact photo. Only ever held in memory.
public struct NamedFace: Sendable, Equatable {
    public var name: String
    public var print: FacePrint

    public init(name: String, print: FacePrint) {
        self.name = name
        self.print = print
    }
}

extension People {
    /// Measured the same way as `Limits`, with one photo each for 637 contacts: the right name 99 times in 100, and a wrong
    /// one 1 time in 200 for someone who isn't a contact.
    static let nameable: Float = 0.45
    /// Relatives can look alike, so the next best name must be well behind.
    static let ahead: Float = 0.1

    /// Whose contact photo someone looks like, if it's clear.
    public static func name(for person: Person, among contacts: [NamedFace]) -> String? {
        let face = person.average.values
        let scores = contacts.map { (name: $0.name, likeness: zip(face, $0.print.values).reduce(Float(0)) { $0 + $1.0 * $1.1 }) }
        guard let best = scores.max(by: { $0.likeness < $1.likeness }), best.likeness >= nameable else { return nil }
        // Someone can have two cards.
        let next = scores.filter { $0.name != best.name }.map(\.likeness).max() ?? 0
        return best.likeness - next >= ahead ? best.name : nil
    }
}
