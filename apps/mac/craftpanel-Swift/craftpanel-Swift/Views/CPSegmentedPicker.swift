import SwiftUI

/// just UI's ButtonGroup, "the corner game": buttons in a row with round outer corners and small touching ones. The chosen
/// one becomes a pill, and its neighbours round off towards it.
struct CPSegmentedPicker<T: Hashable>: View {
    @Binding var selection: T
    let options: [(value: T, label: String, symbol: String?)]
    @Environment(\.accessibilityReduceMotion) private var still

    init(selection: Binding<T>, options: [(value: T, label: String, symbol: String?)]) {
        self._selection = selection
        self.options = options
    }

    init(selection: Binding<T>, labels: [(T, String)]) {
        self._selection = selection
        self.options = labels.map { ($0.0, $0.1, nil) }
    }

    var body: some View {
        let chosen = options.firstIndex { $0.value == selection }
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.element.value) { i, option in
                Segment(label: option.label, symbol: option.symbol, on: i == chosen, corners: CPCorners.row(i, of: options.count, chosen: chosen)) {
                    withAnimation(still ? nil : CPMotion.hover) { selection = option.value }
                }
            }
        }
    }

    private struct Segment: View {
        let label: String
        let symbol: String?
        let on: Bool
        let corners: (left: CGFloat, right: CGFloat)
        let action: () -> Void
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let radii = RectangleCornerRadii(left: corners.left, right: corners.right)
            let shape = UnevenRoundedRectangle(cornerRadii: radii, style: .circular)
            Button(action: action) {
                HStack(spacing: 7) {
                    if let symbol { Image(icon: symbol).font(.system(size: 16)) }
                    Text(label).font(CPFont.text(13, weight: on ? .semibold : .medium)).lineLimit(1)
                }
                .foregroundStyle(on ? CPColor.ink : CPColor.inkDim)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity).frame(height: CPControl.height)
                .background(on ? CPColor.surface4 : hovering && isEnabled ? CPColor.surface3 : CPColor.surface2, in: shape)
                .contentShape(shape)
            }
            .cpPlain(corners: radii)
            .onHover { hovering = $0 }
            .animation(CPMotion.hover, value: hovering)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }
}

extension RectangleCornerRadii {
    init(left: CGFloat, right: CGFloat) { self.init(topLeading: left, bottomLeading: left, bottomTrailing: right, topTrailing: right) }
    init(top: CGFloat, bottom: CGFloat) { self.init(topLeading: top, bottomLeading: bottom, bottomTrailing: bottom, topTrailing: top) }
}

/// The corner rule, as plain numbers so it can be tested.
nonisolated enum CPCorners {
    static let outer: CGFloat = 20, touching: CGFloat = 6, nearChosen: CGFloat = 14

    static func row(_ i: Int, of count: Int, chosen: Int?) -> (left: CGFloat, right: CGFloat) {
        if i == chosen { return (outer, outer) }
        return (i == 0 ? outer : i - 1 == chosen ? nearChosen : touching,
                i == count - 1 ? outer : i + 1 == chosen ? nearChosen : touching)
    }

    /// The same rule going down a list. Rows are taller than buttons, so the chosen one needs `pill`, half its height.
    static func column(_ i: Int, of count: Int, chosen: Int?, pill: CGFloat) -> (top: CGFloat, bottom: CGFloat) {
        let c = row(i, of: count, chosen: chosen)
        return i == chosen ? (pill, pill) : (c.left, c.right)
    }

    /// The corners of a block of cards: large where the block itself ends, and all round for the chosen card. The corners
    /// that lie against the chosen card open up a little, like in the other corner games.
    static func block(_ rows: [Int], chosen: Int? = nil, outer: CGFloat = 24) -> [RectangleCornerRadii] {
        let cells = rows.enumerated().flatMap { r, count in (0..<count).map { (row: r, left: CGFloat($0) / CGFloat(count), right: CGFloat($0 + 1) / CGFloat(count)) } }
        let on = chosen.flatMap { cells.indices.contains($0) ? cells[$0] : nil }
        return cells.enumerated().map { i, c in
            func corner(top: Bool, left: Bool) -> CGFloat {
                if i == chosen { return outer }
                if c.row == (top ? 0 : rows.count - 1), left ? c.left == 0 : c.right == 1 { return outer }
                guard let on else { return touching }
                let x = left ? c.left + 0.001 : c.right - 0.001             // just inside the card, so a diagonal neighbour doesn't count
                let beside = on.row == c.row && abs((left ? c.left : c.right) - (left ? on.right : on.left)) < 0.001
                let above = on.row == c.row + (top ? -1 : 1) && x > on.left && x < on.right
                return beside || above ? nearChosen : touching
            }
            return RectangleCornerRadii(topLeading: corner(top: true, left: true), bottomLeading: corner(top: false, left: true),
                                        bottomTrailing: corner(top: false, left: false), topTrailing: corner(top: true, left: false))
        }
    }
}
