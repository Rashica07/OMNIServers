import SwiftUI

/// Shows the current notice, bottom centre of the content pane, above the line where you type in Console and Chat so it
/// never covers Send.
struct ToastOverlay: View {
    @State private var toasts = Toasts.shared
    @Environment(\.accessibilityReduceMotion) private var still
    /// Clears the pane's edge (14), the command line (54) and a gap.
    static let bottom: CGFloat = 78

    var body: some View {
        ZStack {
            if let item = toasts.current {
                ToastView(item: item) {
                    toasts.dismiss(item.id)
                } open: { server in
                    AppRouter.shared.destination = .server(server, .chat)
                    toasts.dismiss(item.id)
                }
                .id(item.id)
                .transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, Self.bottom)
        .animation(still ? .linear(duration: 0.15) : .timingCurve(0.16, 1, 0.3, 1, duration: 0.5), value: toasts.current)
    }
}

/// just UI's toast: a pill, 60 high, with a line at the bottom that runs out.
struct ToastView: View {
    let item: Toasts.Item
    var close: () -> Void = {}
    var open: (UUID) -> Void = { _ in }
    @State private var left: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        HStack(spacing: 12) {
            Image(icon: item.symbol).font(.system(size: 18))
                .foregroundStyle(item.isError ? CPColor.badSoft : item.serverID != nil ? CPColor.inkDim : CPColor.okSoft)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(CPFont.text(14, weight: .semibold)).foregroundStyle(CPColor.ink).lineLimit(item.detail.isEmpty ? 2 : 1)
                if !item.detail.isEmpty { Text(item.detail).font(CPFont.text(12)).foregroundStyle(CPColor.inkDim).lineLimit(2) }
            }
            Spacer(minLength: 0)
            if let id = item.serverID {
                Button("Open chat") { open(id) }.cpButton(size: .sm)
            }
            IconButton(icon: "x", size: 32, help: "Close this notice", action: close)
        }
        .padding(.leading, 22).padding(.trailing, 14).padding(.vertical, 9)
        .frame(minHeight: 60)
        .background(CPColor.overlay).background(CPColor.solid)      // overlay lets 4% through, and words behind it would show
        .overlay(alignment: .bottomLeading) {
            if !still {
                GeometryReader { g in Rectangle().fill(CPColor.ink.opacity(0.5)).frame(width: g.size.width * left) }.frame(height: 3)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .circular))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .circular).strokeBorder(CPColor.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.28), radius: 7, y: 6)      // 14 px blur on the web is radius 7 here
        .frame(maxWidth: 440)
        .onAppear { withAnimation(.linear(duration: item.seconds)) { left = 0 } }
    }
}
