import SwiftUI

/// One big picture with smaller ones stacked beside it, or below it.
struct Collage: Layout {
    /// How many small ones to a column.
    var rows = 2
    /// How much wider the big one is.
    var lead: CGFloat = 2
    /// The big one on top, with the small ones in a row underneath.
    var isUpright = false
    /// The big one on the right.
    var isFlipped = false
    var gap: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // Worked out lying down, then turned if it's upright.
        let size = isUpright ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        for (view, spot) in zip(subviews, spots(subviews.count, in: size)) {
            var spot = spot
            if isUpright { spot = CGRect(x: spot.minY, y: spot.minX, width: spot.height, height: spot.width) }
            if isFlipped { spot.origin.x = bounds.width - spot.maxX }
            view.place(at: CGPoint(x: bounds.minX + spot.minX, y: bounds.minY + spot.minY), proposal: .init(spot.size))
        }
    }

    private func spots(_ count: Int, in size: CGSize) -> [CGRect] {
        guard count > 0 else { return [] }
        let small = count - 1
        let columns = (small + rows - 1) / rows
        let unit = (size.width - gap * CGFloat(columns)) / (lead + CGFloat(columns))
        let big = columns == 0 ? size.width : unit * lead
        return [CGRect(x: 0, y: 0, width: big, height: size.height)] + (0..<small).map { index in
            let (column, row) = index.quotientAndRemainder(dividingBy: rows)
            let inColumn = CGFloat(min(rows, small - column * rows))
            let height = (size.height - gap * (inColumn - 1)) / inColumn
            return CGRect(x: big + gap + CGFloat(column) * (unit + gap), y: CGFloat(row) * (height + gap), width: unit, height: height)
        }
    }
}

extension [String] {
    /// A few that show what's in here, with the middle one first because that's the cover.
    func spread(_ most: Int) -> [String] {
        guard count > most, most > 1 else { return self }
        let picked = (0..<most).map { self[$0 * (count - 1) / (most - 1)] }
        return [picked[most / 2]] + picked[..<(most / 2)] + picked[(most / 2 + 1)...]
    }
}
