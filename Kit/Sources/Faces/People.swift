import Accelerate
import Foundation

/// The faces found in one photo. Saved even when there are none, so the photo isn't looked at again.
public struct PhotoFaces: Codable, Sendable, Equatable, Identifiable {
    /// The photo's local ID. Face data stays on the device that made it, so nothing else is needed.
    public var id: String
    public var faces: [FoundFace]

    public init(id: String, faces: [FoundFace]) {
        self.id = id
        self.faces = faces
    }
}

/// Someone who keeps turning up. Who they are is only known once the owner says.
public struct Person: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    /// The decision that named them, which may have been made on another device.
    public var link: String?
    /// The average of their faces, so they're still the same person after new photos arrive.
    var average: FacePrint

    /// What proposals and decisions about them go by.
    public var proposal: String { link ?? id }
}

/// One person's photos.
public struct Group: Sendable, Equatable {
    public struct Match: Sendable, Equatable {
        public var photo: String
        public var face: FoundFace
        /// How close this face is to the person's average, up to 1.
        public var likeness: Float
    }

    public var person: Person
    public var sure: [Match]
    /// Close, but not close enough to put in an album without asking.
    public var unsure: [Match]
}

public enum People {
    /// How alike a face and a person's average must be. Chosen on 1,667 photos from Labeled Faces in the Wild, where it
    /// found all 40 people who were in ten or more, with 1,046 of their 1,067 photos and nobody else's. Those are press
    /// photos of adults. Children and close relatives are harder.
    struct Limits: Sendable {
        var sure: Float = 0.5
        /// Close, but worth asking about.
        var unsure: Float = 0.4
        /// Two averages this alike are the same person.
        var same: Float = 0.6
        /// Blurred and turned-away faces can join a person, but don't start one.
        var clear: Float = 0.3
    }
    /// Fewer photos than this aren't worth asking about.
    public static let fewestPhotos = 10

    /// Sorts every face into people, keeping the ones already known.
    public static func group(_ photos: [PhotoFaces], known: [Person] = []) -> [Group] { group(photos, known: known, limits: Limits()) }

    static func group(_ photos: [PhotoFaces], known: [Person], limits: Limits) -> [Group] {
        let faces = photos.flatMap { photo in photo.faces.map { (photo: photo.id, face: $0) } }
        guard !faces.isEmpty else { return [] }
        let prints = faces.map(\.face.print.values)
        var averages = Averages(known.map(\.average.values))

        // Clearest first, so each person starts from good examples.
        let order = faces.indices.sorted { (faces[$0].face.quality, faces[$0].photo) > (faces[$1].face.quality, faces[$1].photo) }
        for index in order where faces[index].face.quality >= limits.clear {
            if let (person, likeness) = averages.closest(to: prints[index]), likeness >= limits.sure {
                averages.add(prints[index], to: person)
            } else {
                averages.start(with: prints[index])
            }
        }
        averages.merge(above: limits.same, keepingFirst: known.count)

        // Early choices were made with little to go on, so sort everything again against the finished averages.
        var matches: [[Group.Match]] = []
        for round in 0..<2 {
            matches = assign(faces, prints, averages, limits)
            guard round == 0 else { break }
            let settled = matches.enumerated().map { person, found in
                let good = found.filter { $0.likeness >= limits.sure }
                return (isAlone: person >= known.count && good.count < 2, average: good.isEmpty ? averages.values(person) : Averages.mean(good.map(\.face.print.values)))
            }
            averages = Averages(settled.filter { !$0.isAlone }.map(\.average))
            // A face on its own is always most like itself, so it'd never join anyone. If it passes for someone, it's them.
            for face in settled where face.isAlone {
                if let (_, likeness) = averages.closest(to: face.average), likeness >= limits.sure { continue }
                averages.start(with: face.average)
            }
            // Someone who started out as two people may only look like one now that both averages have settled.
            averages.merge(above: limits.same, keepingFirst: known.count)
        }
        return matches.enumerated().compactMap { index, found in
            let isKnown = index < known.count
            guard isKnown || found.contains(where: { $0.likeness >= limits.sure }), let average = FacePrint(averages.values(index)) else { return nil }
            var person = isKnown ? known[index] : Person(id: "person-\(UUID().uuidString)", link: nil, average: average)
            // Someone with no photos left keeps the average they had.
            if !found.isEmpty { person.average = average }
            return Group(person: person, sure: found.filter { $0.likeness >= limits.sure }, unsure: found.filter { $0.likeness < limits.sure })
        }
    }

    /// Every face that belongs to these groups, by photo. Someone can be in a collage or a mirror twice,
    /// and `group` only keeps one of those.
    public static func faces(of groups: [Group], in photos: [PhotoFaces]) -> [String: [FoundFace]] {
        var all = Dictionary(grouping: groups.flatMap { $0.sure + $0.unsure }, by: \.photo).mapValues { $0.map(\.face) }
        let averages = Averages(groups.map(\.person.average.values))
        for photo in photos {
            for face in photo.faces where averages.closest(to: face.print.values).map({ $0.likeness >= Limits().sure }) == true {
                if all[photo.id]?.contains(face) != true { all[photo.id, default: []].append(face) }
            }
        }
        return all
    }

    /// Nobody is in a photo twice, so when two faces both look like someone, only the closer one is them.
    private static func assign(_ faces: [(photo: String, face: FoundFace)], _ prints: [[Float]], _ averages: Averages, _ limits: Limits) -> [[Group.Match]] {
        var best: [Int: [String: Group.Match]] = [:]
        for (index, item) in faces.enumerated() {
            guard let (person, likeness) = averages.closest(to: prints[index]), likeness >= limits.unsure else { continue }
            if let other = best[person]?[item.photo], other.likeness >= likeness { continue }
            best[person, default: [:]][item.photo] = .init(photo: item.photo, face: item.face, likeness: likeness)
        }
        return (0..<averages.count).map { person in (best[person] ?? [:]).values.sorted { ($0.likeness, $0.photo) > ($1.likeness, $1.photo) } }
    }
}

/// Running averages, kept in one block so a face can be compared with everyone at once.
struct Averages {
    private var sums: [Float] = []
    private var units: [Float] = []
    private(set) var count = 0

    init(_ start: [[Float]]) { start.forEach { self.start(with: $0) } }

    func values(_ index: Int) -> [Float] { Array(units[range(index)]) }

    private func range(_ index: Int) -> Range<Int> { index * FacePrint.length..<(index + 1) * FacePrint.length }

    mutating func start(with print: [Float]) {
        sums += print
        units += Self.unit(print)
        count += 1
    }

    mutating func add(_ print: [Float], to index: Int) {
        let sum = vDSP.add(sums[range(index)], print)
        sums.replaceSubrange(range(index), with: sum)
        units.replaceSubrange(range(index), with: Self.unit(sum))
    }

    func closest(to print: [Float]) -> (index: Int, likeness: Float)? {
        guard count > 0 else { return nil }
        var all = [Float](repeating: 0, count: count)
        vDSP_mmul(units, 1, print, 1, &all, 1, vDSP_Length(count), 1, vDSP_Length(FacePrint.length))
        let (index, likeness) = vDSP.indexOfMaximum(all)
        return (Int(index), likeness)
    }

    /// Joins people who turn out to be the same one. Known people come first and are never joined to each other:
    /// the owner may have said they're different.
    mutating func merge(above limit: Float, keepingFirst known: Int) {
        var index = known
        while index < count {
            let mine = values(index)
            var all = [Float](repeating: 0, count: index)
            if index > 0 { vDSP_mmul(units, 1, mine, 1, &all, 1, vDSP_Length(index), 1, vDSP_Length(FacePrint.length)) }
            if index > 0, case let (other, likeness) = vDSP.indexOfMaximum(all), likeness >= limit {
                add(Array(sums[range(index)]), to: Int(other))
                sums.removeSubrange(range(index))
                units.removeSubrange(range(index))
                count -= 1
            } else {
                index += 1
            }
        }
    }

    static func mean(_ prints: [[Float]]) -> [Float] { prints.dropFirst().reduce(prints[0]) { vDSP.add($0, $1) } }

    private static func unit(_ values: [Float]) -> [Float] {
        let size = vDSP.sumOfSquares(values).squareRoot()
        return size > 0 ? vDSP.divide(values, size) : values
    }
}
