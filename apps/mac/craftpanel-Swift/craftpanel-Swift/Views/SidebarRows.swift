import SwiftUI

/// The rows of the sidebar, wide and as icons. Rows that belong together stand 3 apart and play the corner game
/// (`CPCorners.column`): large outside, small where they touch, and the chosen one is a pill.
enum CPSidebar {
    static let rowHeight: CGFloat = 46, gap: CGFloat = 3, side: CGFloat = 14, wide: CGFloat = 250, rail: CGFloat = 76
    /// The button that shrinks the sidebar: centred in the narrow strip, and at that same spot in the wide one.
    static let toggle: CGFloat = 28, toggleTop: CGFloat = 12, toggleLeading = (rail - toggle) / 2
}

/// The icon or the status square at the start of a row: both take the same room, so every title starts at the same place.
private struct RowMark: View {
    var icon: String?
    var status: ServerStatus?

    var body: some View {
        ZStack {
            if let icon { Image(icon: icon).font(.system(size: 18)) }
            if let status { StatusMarker(color: status.color, lit: status == .running, size: 9) }
        }
        .frame(width: 18, height: 18)
    }
}

private struct RowSurface: ViewModifier {
    let on: Bool
    let corners: (top: CGFloat, bottom: CGFloat)
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        let shape = UnevenRoundedRectangle(cornerRadii: .init(top: corners.top, bottom: corners.bottom), style: .circular)
        content
            .frame(height: CPSidebar.rowHeight)
            .background(on ? CPColor.surface4 : hovering ? CPColor.surface3 : CPColor.surface2, in: shape)
            .contentShape(shape)
            .onHover { hovering = $0 }
            .animation(CPMotion.hover, value: hovering)
            // Choosing a row: the grey and the pill shape move over, and the neighbours round with it.
            .animation(CPMotion.hover, value: on)
            .animation(still ? nil : CPMotion.hover, value: corners.top)
            .animation(still ? nil : CPMotion.hover, value: corners.bottom)
    }
}

struct SidebarRow: View {
    var icon: String?
    let title: String
    var on = false
    let corners: (top: CGFloat, bottom: CGFloat)
    var help: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RowMark(icon: icon)
                Text(title).font(CPFont.text(14, weight: on ? .semibold : .medium)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? CPColor.ink : CPColor.inkDim)
            .padding(.horizontal, CPSidebar.side)
            .modifier(RowSurface(on: on, corners: corners))
        }
        .cpPlain(corners: .init(top: corners.top, bottom: corners.bottom), ringInside: true)
        .help(help ?? "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A server in the list: its square and name, and on the right the word for its state with the players under it.
struct SidebarServerRow: View {
    let facts: ServerFacts
    var on = false
    let corners: (top: CGFloat, bottom: CGFloat)
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RowMark(status: facts.status)
                VStack(alignment: .leading, spacing: 1) {
                    Text(facts.name).font(CPFont.text(14, weight: on ? .semibold : .medium)).foregroundStyle(CPColor.ink)
                    Text(facts.kind).font(CPFont.text(11)).foregroundStyle(CPColor.inkFaint)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if facts.status != .stopped, facts.status != .unknown {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(facts.status.word).font(CPFont.text(11, weight: .semibold)).foregroundStyle(facts.status.tone.fg)
                        if facts.status == .running {
                            Text(facts.players).font(CPFont.text(11)).monospacedDigit().foregroundStyle(CPColor.inkFaint)
                        }
                    }
                    .fixedSize()
                }
            }
            .padding(.horizontal, CPSidebar.side)
            .modifier(RowSurface(on: on, corners: corners))
        }
        .cpPlain(corners: .init(top: corners.top, bottom: corners.bottom), ringInside: true)
        .help(facts.status == .running ? facts.spokenPlayers : facts.name)
        .accessibilityLabel(facts.spoken)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The same row when the sidebar is a strip of icons: a server shows its first letter.
struct RailTile: View {
    var icon: String?
    var server: ServerFacts?
    var on = false
    let corners: (top: CGFloat, bottom: CGFloat)
    var help = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let server {
                    StatusMarker(color: server.status.color, lit: server.status == .running, size: 8)
                    Text(server.name.prefix(1).uppercased()).font(CPFont.text(17, weight: .semibold))
                }
                if let icon { Image(icon: icon).font(.system(size: 20)) }
            }
            .foregroundStyle(on ? CPColor.ink : CPColor.inkDim)
            .frame(width: 52)
            .modifier(RowSurface(on: on, corners: corners))
        }
        .cpPlain(corners: .init(top: corners.top, bottom: corners.bottom), ringInside: true)
        .iconHelp(server?.spoken ?? help)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
