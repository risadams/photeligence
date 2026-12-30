import Foundation

/// A named town or park.
public struct Place: Sendable, Hashable, Codable {
    public var name: String
    public var region: String
    public var country: String
    public var isPark: Bool
    /// True when the town is too far away to say the photo was taken in it.
    public var isNear: Bool

    public init(name: String, region: String = "", country: String = "", isPark: Bool = false, isNear: Bool = false) {
        self.name = name
        self.region = region
        self.country = country
        self.isPark = isPark
        self.isNear = isNear
    }

    /// "Portland, Maine", "Paris, France", "Yellowstone National Park" or "Near Kiruna, Sweden".
    public var title: String {
        if isPark { return name }
        let usesRegions = ["US", "CA", "AU"].contains(country)
        let area = usesRegions && !region.isEmpty ? region : Locale(identifier: "en_US").localizedString(forRegionCode: country) ?? region
        let town = area.isEmpty || area == name ? name : "\(name), \(area)"
        return isNear ? "Near \(town)" : town
    }
}

/// Turns a location into a place name without going online. See Kit/Data/build_places.py.
public final class PlaceBook: Sendable {
    struct Town: Sendable {
        var spot: Spot
        var name: String
        var region: Int
        var country: String
        /// How far a town's name reaches. A city of a million counts from about ten times as far as a village.
        var reach: Double
    }

    struct Park: Sendable {
        var name: String
        var rings: [[Spot]]
        var south, west, north, east: Double

        /// Counts how many edges a line from the spot crosses. Odd means inside, and holes work out by themselves.
        func contains(_ spot: Spot) -> Bool {
            guard spot.latitude >= south, spot.latitude <= north, spot.longitude >= west, spot.longitude <= east else { return false }
            var inside = false
            for ring in rings {
                var previous = ring[ring.count - 1]
                for corner in ring {
                    if (corner.latitude > spot.latitude) != (previous.latitude > spot.latitude),
                        spot.longitude < (previous.longitude - corner.longitude) * (spot.latitude - corner.latitude)
                            / (previous.latitude - corner.latitude) + corner.longitude
                    { inside.toggle() }
                    previous = corner
                }
            }
            return inside
        }
    }

    private let regions: [String]
    private let towns: [Town]
    private let cells: [Int: [Int]]
    private let parks: [Park]

    public init() throws {
        func lines(_ name: String) throws -> [Substring] {
            guard let url = Bundle.module.url(forResource: name, withExtension: "bin") else { throw CocoaError(.fileNoSuchFile) }
            let data = try (Data(contentsOf: url) as NSData).decompressed(using: .zlib) as Data
            return String(decoding: data, as: UTF8.self).split(separator: "\n")
        }
        let rows = try lines("towns")
        regions = rows.first?.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) ?? []
        towns = rows.dropFirst().compactMap { row in
            let f = row.split(separator: "\t", omittingEmptySubsequences: false)
            guard f.count == 6, let latitude = Double(f[0]), let longitude = Double(f[1]), let region = Int(f[3]), let people = Double(f[5]) else { return nil }
            return Town(
                spot: Spot(latitude, longitude), name: String(f[2]), region: region, country: String(f[4]),
                reach: max(1, pow(people / 1000, 0.33)))
        }
        cells = Dictionary(grouping: towns.indices, by: { [towns] in Self.cell(towns[$0].spot.latitude, towns[$0].spot.longitude) })
        parks = try lines("parks").compactMap { row in
            let f = row.split(separator: "\t", omittingEmptySubsequences: false)
            guard f.count == 3 else { return nil }
            let rings = f[2].split(separator: "|").map { ring in
                ring.split(separator: ";").compactMap { pair -> Spot? in
                    let xy = pair.split(separator: ",").compactMap { Double($0) }
                    return xy.count == 2 ? Spot(xy[0], xy[1]) : nil
                }
            }.filter { $0.count >= 3 }
            let all = rings.joined()
            guard let first = all.first else { return nil }
            return all.reduce(into: Park(
                name: String(f[0]), rings: rings, south: first.latitude, west: first.longitude, north: first.latitude, east: first.longitude)
            ) { park, spot in
                park.south = min(park.south, spot.latitude)
                park.north = max(park.north, spot.latitude)
                park.west = min(park.west, spot.longitude)
                park.east = max(park.east, spot.longitude)
            }
        }
    }

    /// States, provinces and the like that people name on their own: "Vermont", "Ontario", "Scotland".
    public var regionNames: [String] {
        Set(towns.lazy.filter { ["US", "CA", "AU", "GB"].contains($0.country) }.map(\.region)).filter(regions.indices.contains).map { regions[$0] }.filter { !$0.isEmpty }
    }

    private static func cell(_ latitude: Double, _ longitude: Double) -> Int {
        let column = (Int(longitude.rounded(.down)) + 540) % 360
        return Int(latitude.rounded(.down)) * 1000 + column
    }

    /// Beyond this, a photo is "near" a town and not in it.
    static let nearAfter = 25.0
    /// Beyond this, no town is worth naming.
    static let giveUpAfter = 150.0

    public func place(at spot: Spot) -> Place? {
        // The smallest park wins, so a monument inside a bigger park keeps its own name.
        let around = parks.filter { $0.contains(spot) }.min { ($0.north - $0.south) * ($0.east - $0.west) < ($1.north - $1.south) * ($1.east - $1.west) }
        var best: (town: Town, distance: Double)?
        for row in -1...1 {
            for column in -1...1 {
                for index in cells[Self.cell(spot.latitude + Double(row), spot.longitude + Double(column))] ?? [] {
                    let town = towns[index]
                    let distance = spot.kilometres(to: town.spot)
                    if distance <= Self.giveUpAfter, distance / town.reach < best.map({ $0.distance / $0.town.reach }) ?? .infinity {
                        best = (town, distance)
                    }
                }
            }
        }
        if let around {
            // Recreation areas sprawl over city beaches and shorelines, where the town's name says more.
            let inTown = best.map { $0.town.reach > 1.7 && $0.distance < $0.town.reach } ?? false
            if !(around.name.contains("Recreation Area") && inTown) {
                return Place(name: around.name, country: "US", isPark: true)
            }
        }
        guard let best else { return nil }
        return Place(
            name: best.town.name, region: regions.indices.contains(best.town.region) ? regions[best.town.region] : "",
            country: best.town.country, isNear: best.distance > Self.nearAfter)
    }
}
