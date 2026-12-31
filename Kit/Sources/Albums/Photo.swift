import Foundation
import PhotoReading

/// What the album logic needs to know about one photo. Holds no pixels.
public struct Photo: Identifiable, Sendable, Equatable {
    public var id: String
    public var date: Date
    public var spot: Spot?
    public var place: Place?
    public var isScreenshot: Bool
    /// Nil until the photo has been read.
    public var reading: PhotoReading?
    /// What its owner tagged it with, and what they said isn't in it.
    public internal(set) var ownTags: [String] = []
    var removedTags: [String] = []
    /// All there is to go on is the owner's own tags, so nobody can say what isn't in it.
    var isUnread = false

    public init(id: String, date: Date, spot: Spot? = nil, place: Place? = nil, isScreenshot: Bool = false, reading: PhotoReading? = nil) {
        self.id = id
        self.date = date
        self.spot = spot
        self.place = place
        self.isScreenshot = isScreenshot
        self.reading = reading
    }

    /// False for screenshots, receipts, memes and drawings. Unread photos get the benefit of the doubt.
    var looksLikeAPhoto: Bool { !isScreenshot && (reading == nil || reading?.kind == .photo) }
}

/// A point on the map.
public struct Spot: Sendable, Hashable, Codable {
    public var latitude: Double
    public var longitude: Double

    public init(_ latitude: Double, _ longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public func kilometres(to other: Spot) -> Double {
        let radians = Double.pi / 180
        let a = pow(sin((other.latitude - latitude) * radians / 2), 2)
            + cos(latitude * radians) * cos(other.latitude * radians) * pow(sin((other.longitude - longitude) * radians / 2), 2)
        return 12_742 * asin(min(1, sqrt(a)))
    }
}
