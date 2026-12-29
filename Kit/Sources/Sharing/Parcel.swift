import Albums
import Foundation
import PhotoReading

/// A decision as it travels between devices. Photos and albums go by their iCloud IDs, because each
/// device has its own local ones.
public struct SharedDecision: Codable, Sendable, Equatable {
    public enum State: String, Codable, Sendable { case approved, dismissed, undone }

    public var proposal: String
    public var kind: Proposal.Kind
    public var title: String
    public var state: State
    public var album: String?
    public var offered: [String]
    public var added: [String]
    public var date: Date
}

/// What one device sends the others. Never edited once made, so two devices can't overwrite each other.
public struct Parcel: Codable, Sendable, Equatable, Identifiable {
    public static let currentVersion = 1

    public var version = Parcel.currentVersion
    public var id = UUID().uuidString
    public var device: String
    public var date = Date.now
    /// These use iCloud photo IDs too.
    public var readings: [SavedReading] = []
    public var decisions: [SharedDecision] = []

    /// - Parameter cloud: iCloud IDs by local ID, for photos and albums. Readings without one are left out.
    public init(device: String, readings: [SavedReading], decisions: [Decision], cloud: [String: String]) {
        self.device = device
        self.readings = readings.compactMap { reading in
            guard let id = cloud[reading.id] else { return nil }
            var reading = reading
            reading.id = id
            return reading
        }
        self.decisions = decisions.map { decision in
            SharedDecision(
                proposal: decision.proposal, kind: decision.kind, title: decision.title,
                state: decision.isUndone ? .undone : decision.album == nil ? .dismissed : .approved,
                album: decision.album.flatMap { cloud[$0] },
                offered: decision.offered.compactMap { cloud[$0] }.sorted(), added: decision.added.compactMap { cloud[$0] }.sorted(),
                date: decision.date)
        }
    }

    /// Every iCloud ID in here, for looking up in one go.
    public var ids: Set<String> {
        Set(readings.map(\.id)).union(decisions.flatMap { $0.offered + $0.added + [$0.album].compactMap(\.self) })
    }

    public struct Opened: Sendable, Equatable {
        public var readings: [SavedReading] = []
        public var decisions: [Decision] = []
        /// What mentions photos or albums that haven't reached this device yet. Open it again later.
        public var leftover: Parcel?
    }

    /// - Parameter local: Local IDs by iCloud ID. A photo can have more than one when the library holds copies.
    public func open(local: [String: [String]]) -> Opened {
        var opened = Opened()
        var rest = self
        rest.readings = []
        rest.decisions = []
        for reading in readings {
            guard let ids = local[reading.id], !ids.isEmpty else {
                rest.readings.append(reading)
                continue
            }
            opened.readings += ids.map { id in
                var reading = reading
                reading.id = id
                return reading
            }
        }
        for decision in decisions {
            // Used even when incomplete, so a trip approved elsewhere isn't suggested here while photos arrive.
            var here = Decision(
                proposal: decision.proposal, kind: decision.kind, title: decision.title,
                album: decision.state == .approved ? decision.album.flatMap { local[$0]?.first } : nil,
                offered: Set(decision.offered.flatMap { local[$0] ?? [] }), added: Set(decision.added.flatMap { local[$0] ?? [] }),
                date: decision.date)
            here.isUndone = decision.state == .undone
            opened.decisions.append(here)
            let isWaiting = (decision.offered + decision.added).contains { local[$0] == nil } || (decision.state == .approved && here.album == nil)
            if isWaiting, decision.state != .undone { rest.decisions.append(decision) }
        }
        if !rest.readings.isEmpty || !rest.decisions.isEmpty { opened.leftover = rest }
        return opened
    }
}
