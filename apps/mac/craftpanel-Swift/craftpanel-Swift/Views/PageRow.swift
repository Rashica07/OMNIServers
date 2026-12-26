import SwiftUI

/// One row of a list of pages, beside the page itself: a server's pages and the app's settings. The same rows as the
/// Windows/Linux app's: 40 high, 3 apart, with the sidebar's corners.
struct PageRow: View {
    let label: String
    let symbol: String
    let on: Bool
    var names = true
    let corners: (top: CGFloat, bottom: CGFloat)
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let shape = UnevenRoundedRectangle(cornerRadii: .init(top: corners.top, bottom: corners.bottom), style: .circular)
        Button(action: action) {
            HStack(spacing: 10) {
                Image(icon: symbol).font(CPIcon.field()).frame(width: 16)
                if names {
                    Text(label).font(CPFont.body(on ? .semibold : .medium)).lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
            .foregroundStyle(on ? CPColor.ink : CPColor.inkDim)
            .padding(.horizontal, names ? 14 : 0)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(on ? CPColor.surface4 : hovering ? CPColor.surface3 : CPColor.surface2, in: shape)
            .contentShape(shape)
        }
        .cpPlain(corners: .init(top: corners.top, bottom: corners.bottom), ringInside: true)
        .onHover { hovering = $0 }
        .animation(CPMotion.hover, value: hovering)
        .animation(CPMotion.hover, value: on)
        .animation(still ? nil : CPMotion.hover, value: corners.top)
        .animation(still ? nil : CPMotion.hover, value: corners.bottom)
        .iconHelp(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
