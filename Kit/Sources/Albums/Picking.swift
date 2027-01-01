/// Which of the photos on a page have been picked, to do something with all of them.
public struct Picking: Sendable, Equatable {
    public private(set) var isOn = false
    public private(set) var photos: Set<String> = []
    /// The last one that was picked or dropped. Reaching for another takes everything between them.
    private var last: String?

    public init() {}

    public mutating func start(with photo: String? = nil) {
        self = Picking()
        isOn = true
        if let photo { toggle(photo) }
    }

    public mutating func stop() { self = Picking() }

    public mutating func toggle(_ photo: String) {
        isOn = true
        photos.formSymmetricDifference([photo])
        last = photo
    }

    /// Picks everything from the last one to this one.
    public mutating func reach(_ photo: String, along line: [String]) {
        guard let last, let start = line.firstIndex(of: last), let end = line.firstIndex(of: photo) else { return photos.contains(photo) ? () : toggle(photo) }
        photos.formUnion(line[min(start, end)...max(start, end)])
        self.last = photo
    }

    public mutating func pickAll(_ line: [String]) { photos = Set(line) }
    public mutating func pickNone() { photos = [] }

    /// Drops the ones that aren't on the page any more.
    public mutating func keep(only line: [String]) {
        guard isOn, !photos.isEmpty else { return }
        photos.formIntersection(line)
    }
}
