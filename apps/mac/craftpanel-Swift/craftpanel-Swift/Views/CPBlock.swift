import SwiftUI

/// Cards or tiles standing 4 apart, sharing the full width: as many beside each other as fit, and every row full. The
/// cards of a row are equally wide and equally high.
struct CPBlock: Layout {
    /// How many stand in each row, from `CPBlock.rows`.
    let rows: [Int]
    nonisolated static let gap: CGFloat = 4

    /// Shares `count` things out over rows: four with room for three become 2 and 2, five become 3 and 2.
    nonisolated static func rows(_ count: Int, width: CGFloat, least: CGFloat, most: Int) -> [Int] {
        guard count > 0 else { return [] }
        let fit = min(most, max(1, Int((width + gap) / (least + gap))))
        let rows = (count + fit - 1) / fit
        return (0..<rows).map { count / rows + ($0 < count % rows ? 1 : 0) }
    }

    /// Each row: its things, how wide each of them is, and how high the row is.
    private func measure(_ width: CGFloat, _ subviews: Subviews) -> [(cells: Subviews.SubSequence, width: CGFloat, height: CGFloat)] {
        var first = 0
        return rows.map { count in
            let cells = subviews[first..<min(subviews.count, first + count)]
            first += count
            let w = max(0, (width - Self.gap * CGFloat(count - 1)) / CGFloat(count))
            return (cells, w, cells.map { $0.sizeThatFits(.init(width: w, height: nil)).height }.max() ?? 0)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 800, height: 0)).width
        let heights = measure(width, subviews).map(\.height)
        return CGSize(width: width, height: heights.reduce(0, +) + Self.gap * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in measure(bounds.width, subviews) {
            for (i, cell) in row.cells.enumerated() {
                cell.place(at: CGPoint(x: bounds.minX + CGFloat(i) * (row.width + Self.gap), y: y), proposal: .init(width: row.width, height: row.height))
            }
            y += row.height + Self.gap
        }
    }
}
