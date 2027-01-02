import Accelerate
import CoreGraphics
import Foundation

/// A photo boiled down to 16 by 16 grays and a hint of color. Enough to say which photos might be the same picture, and far
/// too little to see what's in them. Whether they really are takes a `CloseLook`.
///
/// Apple has a request for comparing pictures, but it goes by what's in them. On 480 test photos it put some unrelated ones
/// closer together (0.19) than a photo and its own half-size copy (0.37).
public struct Look: Codable, Sendable, Equatable {
    static let side = 16
    /// Plenty to work from, and small enough that even a Mac that keeps its photos in iCloud has it on hand.
    public static let pixels = 128

    /// Row by row from the top.
    var grays: Data
    /// How much redder and bluer than gray each of 4 by 4 patches is.
    var tints: Data

    /// Nil if it can't be drawn.
    public init?(_ image: CGImage) {
        // Drawn bigger and averaged here. Drawing something this small skips pixels, and not the same ones for every size of copy.
        let wide = Self.side * 8, patch = wide / 4
        var pixels = [UInt8](repeating: 0, count: wide * wide * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: wide, height: wide, bitsPerComponent: 8, bytesPerRow: wide * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: wide))
            return true
        }
        guard isDrawn else { return nil }
        var grays = [Float](repeating: 0, count: Self.side * Self.side), tints = [Float](repeating: 0, count: 32)
        for y in 0..<wide {
            for x in 0..<wide {
                let start = (y * wide + x) * 4
                let red = Float(pixels[start]), green = Float(pixels[start + 1]), blue = Float(pixels[start + 2])
                let gray = 0.299 * red + 0.587 * green + 0.114 * blue
                grays[y / 8 * Self.side + x / 8] += gray / 64
                let tint = (y / patch * 4 + x / patch) * 2
                tints[tint] += (red - gray) / Float(patch * patch)
                tints[tint + 1] += (blue - gray) / Float(patch * patch)
            }
        }
        self.grays = Data(grays.map { UInt8(min(255, max(0, $0.rounded()))) })
        self.tints = Data(tints.map { UInt8(bitPattern: Int8(min(127, max(-128, $0.rounded())))) })
    }
}

extension Look {
    /// Bright and colorless, like a scanned letter.
    public var isPage: Bool {
        grays.reduce(0) { $0 + Int($1) } > 190 * grays.count && tints.allSatisfy { abs(Int(Int8(bitPattern: $0))) <= 10 }
    }
}

extension Look {
    fileprivate static func blurred(_ grays: [Float], side: Int) -> [Float] {
        let last = side - 1
        /// Half of each square, and a quarter of the ones on either side.
        func pass(_ from: [Float], _ step: (across: Int, down: Int)) -> [Float] {
            from.indices.map { place in
                let (x, y) = (place % side, place / side)
                let before = max(0, y - step.down) * side + max(0, x - step.across), after = min(last, y + step.down) * side + min(last, x + step.across)
                return from[place] / 2 + (from[before] + from[after]) / 4
            }
        }
        return pass(pass(grays, (1, 0)), (0, 1))
    }
}

/// A look, worked out as far as it can be before comparing it with others.
public struct ComparableLook: Sendable {
    private static let side = Look.side
    private let grays: [Float]
    private let tints: [Float]
    /// The grays, blurred a little. Otherwise a hand that moved by half a square would hide a match.
    private let soft: [Float]
    /// The grays with the average taken out, scaled so that multiplying two of them gives how alike they are.
    private let shape: [Float]
    /// Which parts are lighter than the middle. Photos of the same picture agree on nearly all of these, whatever
    /// their size or brightness, so it says where to look for a match.
    public let pattern: UInt64
    /// Nearly one color, like a photo of the inside of a pocket. There's nothing there to compare.
    public let isPlain: Bool

    public init(_ look: Look) {
        let grays = look.grays.map(Float.init)
        self.grays = grays
        soft = Look.blurred(grays, side: Self.side)
        tints = look.tints.map { Float(Int8(bitPattern: $0)) }
        let average = vDSP.mean(grays), centered = vDSP.add(-average, grays), size = vDSP.sumOfSquares(centered).squareRoot()
        isPlain = size < 5 * Float(Self.side)
        shape = isPlain ? centered : vDSP.divide(centered, size)
        let half = Self.side / 2
        let blocks = (0..<half * half).map { block in
            let at = block / half * 2 * Self.side + block % half * 2
            return grays[at] + grays[at + 1] + grays[at + Self.side] + grays[at + Self.side + 1]
        }
        let middle = blocks.sorted()[blocks.count / 2]
        pattern = blocks.enumerated().reduce(0) { $1.element > middle ? $0 | 1 << UInt64($1.offset) : $0 }
    }

    /// Perhaps the same picture, whatever was done to its light or color. On test photos, copies in other sizes scored 0.99 or more,
    /// and the closest two unrelated ones 0.93.
    /// It can't see small things: with 1% of a photo swapped for something else, 64% still passed.
    public func isSamePicture(as other: ComparableLook) -> Bool { !isPlain && !other.isPlain && vDSP.dot(shape, other.shape) >= 0.985 }

    /// The same picture with nothing done to it but saving it again, perhaps smaller. On test photos this held for 99% of
    /// copies, and for 1% of ones that had been brightened, warmed or made black and white.
    public func isCopy(of other: ComparableLook) -> Bool {
        isSamePicture(as: other) && vDSP.meanMagnitude(vDSP.subtract(grays, other.grays)) <= 4 && vDSP.meanMagnitude(vDSP.subtract(tints, other.tints)) <= 2
    }

    /// The same view, give or take a hand that moved. Only worth asking about photos taken moments apart: over years, two
    /// different beaches can look this much alike. On photos shifted and turned at random, the way a hand would, this
    /// found 99.9% of takes, and mistook 0.08% of unrelated pairs for them.
    public func isSameView(as other: ComparableLook) -> Bool {
        guard !isPlain, !other.isPlain else { return false }
        let reach = -2...2
        return reach.contains { down in reach.contains { across in likeness(to: other, across: across, down: down) >= 0.9 } }
    }

    /// 1 for the same picture and around 0 for unrelated ones, comparing only where they overlap once this one is moved.
    private func likeness(to other: ComparableLook, across: Int, down: Int) -> Float {
        let width = Self.side - abs(across), rows = Self.side - abs(down), count = Float(width * rows)
        var (sum, otherSum, squares, otherSquares, products) = (Float(0), Float(0), Float(0), Float(0), Float(0))
        for row in 0..<rows {
            let start = (row + max(0, down)) * Self.side + max(0, across), otherStart = (row + max(0, -down)) * Self.side + max(0, -across)
            let (mine, theirs) = (soft[start..<start + width], other.soft[otherStart..<otherStart + width])
            sum += vDSP.sum(mine)
            otherSum += vDSP.sum(theirs)
            squares += vDSP.sumOfSquares(mine)
            otherSquares += vDSP.sumOfSquares(theirs)
            products += vDSP.dot(mine, theirs)
        }
        let spread = (squares - sum * sum / count) * (otherSquares - otherSum * otherSum / count)
        return spread > 1 ? (products - sum * otherSum / count) / spread.squareRoot() : 0
    }
}

/// 64 by 64 grays, for making sure that two photos really are the same picture. Only for photos whose `Look` is like another's.
public struct CloseLook: Codable, Sendable, Equatable {
    static let side = 64
    /// The size of photo it's made from. With a smaller one, copies look as different as two photos can.
    public static let pixels = 512

    var grays: Data

    /// Nil if it can't be drawn.
    public init?(_ image: CGImage) {
        let wide = Self.pixels, cell = wide / Self.side
        var pixels = [UInt8](repeating: 0, count: wide * wide)
        let isDrawn = pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: wide, height: wide, bitsPerComponent: 8, bytesPerRow: wide, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: wide))
            return true
        }
        guard isDrawn else { return nil }
        var sums = [Int](repeating: 0, count: Self.side * Self.side)
        pixels.withUnsafeBufferPointer { pixels in
            for y in 0..<wide { for x in 0..<wide { sums[y / cell * Self.side + x / cell] += Int(pixels[y * wide + x]) } }
        }
        grays = Data(sums.map { UInt8($0 / (cell * cell)) })
    }
}

/// A close look, worked out as far as it can be before comparing it with others.
public struct ComparableCloseLook: Sendable {
    private static let side = CloseLook.side
    /// With the average taken out.
    private let grays: [Float]
    /// Blurred a little. Shrinking a photo twice moves its edges by a hair.
    private let soft: [Float]
    private let energy: Float

    public init(_ look: CloseLook) {
        let all = look.grays.map(Float.init), centered = vDSP.add(-vDSP.mean(all), all)
        grays = centered
        soft = Look.blurred(centered, side: Self.side)
        energy = vDSP.sumOfSquares(centered)
    }

    /// Nothing in one is missing from the other. Goes by the spot where they differ most, because a child who has walked out of the
    /// picture hardly changes the average. A different light all over doesn't count. It still misses some changed words.
    public func isSame(as other: ComparableCloseLook) -> Bool {
        // The one with more contrast sets the scale.
        let (one, two) = energy >= other.energy ? (self, other) : (other, self)
        guard two.energy > 1 else { return false }
        let gain = vDSP.dot(one.grays, two.grays) / two.energy
        return Self.worst(one.soft, two.soft, gain) <= 14
    }

    /// The biggest difference, averaged over 2 by 2 cells.
    static func worst(_ one: [Float], _ two: [Float], _ gain: Float) -> Float {
        let apart = vDSP.absolute(vDSP.subtract(one, vDSP.multiply(gain, two))), side = side
        return apart.withUnsafeBufferPointer { apart in
            var worst: Float = 0
            for y in 0..<side - 1 {
                for x in 0..<side - 1 {
                    let at = y * side + x
                    worst = max(worst, apart[at] + apart[at + 1] + apart[at + side] + apart[at + side + 1])
                }
            }
            return worst / 4
        }
    }
}
