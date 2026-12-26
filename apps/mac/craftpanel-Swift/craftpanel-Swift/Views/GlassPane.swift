import SwiftUI

/// The look of the window: two see-through panes over a quiet picture.
enum CPPane {
    case sidebar, content

    /// Corners on the outside of the window are large, the ones facing the other pane are small.
    var shape: UnevenRoundedRectangle {
        let outer: CGFloat = 26, inner: CGFloat = 10
        return self == .sidebar
            ? UnevenRoundedRectangle(topLeadingRadius: outer, bottomLeadingRadius: outer, bottomTrailingRadius: inner, topTrailingRadius: inner, style: .continuous)
            : UnevenRoundedRectangle(topLeadingRadius: inner, bottomLeadingRadius: inner, bottomTrailingRadius: outer, topTrailingRadius: outer, style: .continuous)
    }

    var fill: Color {
        let p = CPColor.palette
        guard CPPaletteBox.shared.glass else { return p.solid.color }
        return (self == .sidebar ? p.surface : p.bg).color
    }

    /// Between the panes, and between the panes and the window's edge.
    static let gap: CGFloat = 9, inset: CGFloat = 14
}

extension View {
    /// Paints the glass behind a pane. Only the main window's sidebar and content use it, once each.
    func cpPane(_ pane: CPPane) -> some View { modifier(GlassPane(pane: pane)) }
}

/// A modifier of its own, so the pane follows a new theme by itself wherever it is used.
private struct GlassPane: ViewModifier {
    let pane: CPPane

    func body(content: Content) -> some View {
        content.background(pane.fill)
            .clipShape(pane.shape)
            .overlay(pane.shape.strokeBorder(CPColor.line, lineWidth: 1).allowsHitTesting(false))
    }
}

/// The picture behind the panes: our own cube, blurred once in advance (`scripts/make_backdrop.sh`). Live blur would
/// cost graphics power while a game server is running.
struct CPBackdrop: View {
    private static let dark = picture("backdrop-dark"), light = picture("backdrop-light")
    private static func picture(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "jpg").flatMap(NSImage.init(contentsOf:))
    }

    var body: some View {
        CPColor.backdrop.overlay {
            if CPPaletteBox.shared.glass, let image = CPColor.palette.isLight ? Self.light : Self.dark {
                Image(nsImage: image).resizable().scaledToFill().accessibilityHidden(true)
            }
        }
        .clipped()
        .ignoresSafeArea()
    }
}
