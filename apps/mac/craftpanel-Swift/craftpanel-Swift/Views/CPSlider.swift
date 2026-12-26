import SwiftUI

/// just UI has no slider: this is the bar of its TokenBox (6 pt, filled) with a round handle. It can be dragged, clicked,
/// and moved with the arrow keys.
struct CPSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    /// Small ticks drawn on the track (e.g. the RAM safe limit).
    var markers: [Double] = []
    /// What is being set, and how a value reads, for VoiceOver.
    let label: String
    var format: (Double) -> String = { "\(Int($0))" }

    @State private var hovering = false
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var isEnabled
    private let knob: CGFloat = 20

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width, mid = geo.size.height / 2
            let x = knob / 2 + (width - knob) * CGFloat(Self.fraction(value, range))

            ZStack(alignment: .leading) {
                Capsule().fill(CPColor.surface4).frame(height: 6)
                Capsule().fill(CPColor.ink).frame(width: x, height: 6)
                ForEach(markers.filter { range.contains($0) }, id: \.self) { m in
                    Capsule().fill(CPColor.warn).frame(width: 2, height: 14)
                        .position(x: knob / 2 + (width - knob) * CGFloat(Self.fraction(m, range)), y: mid)
                }
                Circle()
                    .fill(CPColor.ink)
                    .overlay(Circle().strokeBorder(CPColor.solid, lineWidth: 3))
                    .frame(width: knob, height: knob)
                    .scaleEffect(hovering && isEnabled ? 1.1 : 1)
                    .cpFocusRing(Circle(), on: focused)
                    .position(x: x, y: mid)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { g in
                    focused = true
                    let p = Double(min(max(0, (g.location.x - knob / 2) / max(1, width - knob)), 1))
                    value = Self.snap(range.lowerBound + p * (range.upperBound - range.lowerBound), range, step)
                }
            )
        }
        .frame(height: 28)
        .opacity(isEnabled ? 1 : 0.4)
        .onHover { hovering = $0 }
        .animation(CPMotion.hover, value: hovering)
        .focusable(isEnabled, interactions: .edit)
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.leftArrow, .downArrow, .rightArrow, .upArrow, .home, .end, .pageUp, .pageDown], phases: [.down, .repeat]) { press in
            guard let v = Self.moved(value, by: press.key, range, step) else { return .ignored }
            value = v
            return .handled
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { value = Self.moved(value, by: $0 == .increment ? .rightArrow : .leftArrow, range, step) ?? value }
    }

    nonisolated static func fraction(_ v: Double, _ r: ClosedRange<Double>) -> Double {
        r.upperBound > r.lowerBound ? min(max(0, (v - r.lowerBound) / (r.upperBound - r.lowerBound)), 1) : 0
    }

    /// To the nearest step, never outside the range (the ends may not be a whole number of steps).
    nonisolated static func snap(_ v: Double, _ r: ClosedRange<Double>, _ step: Double) -> Double {
        min(max((v / step).rounded() * step, r.lowerBound), r.upperBound)
    }

    /// Where a key takes the handle, or nil for a key that means nothing here.
    nonisolated static func moved(_ v: Double, by key: KeyEquivalent, _ r: ClosedRange<Double>, _ step: Double) -> Double? {
        switch key {
        case .leftArrow, .downArrow: snap(v - step, r, step)
        case .rightArrow, .upArrow: snap(v + step, r, step)
        case .pageDown: snap(v - step * 4, r, step)
        case .pageUp: snap(v + step * 4, r, step)
        case .home: r.lowerBound
        case .end: r.upperBound
        default: nil
        }
    }
}
