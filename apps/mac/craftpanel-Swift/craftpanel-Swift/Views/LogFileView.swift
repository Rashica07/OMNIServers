import SwiftUI

/// Tail of `logs/latest.log`. Works for any server -- managed,
/// reattached, or one started outside OMNIServers entirely -- which is
/// why it's a peer of the live console rather than a fallback buried in
/// a menu. Direct port of `LogView.tsx`, including its sticky-scroll
/// behavior (only follows new output if you were already near the
/// bottom) and its "snapshot" notice when the server isn't running.
/// What `logs/latest.log` says at its end, kept by the console so its tools and this view see the same text.
@Observable @MainActor final class LogTail {
    var text: String?
    var errorText: String?
    private var record: String?

    func fetch(_ record: ServerRecord) async {
        self.record = record.path
        do {
            let dir = URL(fileURLWithPath: record.path)
            text = try await Task.detached(priority: .userInitiated) { try ServerFileBrowser.tail(root: dir, rel: nil, maxLines: 500) }.value
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
    }
}

/// The end of `logs/latest.log`. It works for any server: managed, reattached, or one started outside OMNIServers.
/// It follows new output only while you are near the bottom.
struct LogFileView: View {
    let tail: LogTail
    let retry: () -> Void
    @State private var stickToBottom = true

    var body: some View {
        content.consoleWell()
    }

    @ViewBuilder
    private var content: some View {
        if let errorText = tail.errorText {
            VStack(spacing: 8) {
                Text("Can't read the log")
                    .font(CPFont.text(12, weight: .medium))
                    .foregroundStyle(CPColor.consoleInk)
                Text("The server hasn't written logs/latest.log yet, or the folder moved.")
                    .font(CPFont.text(10))
                    .foregroundStyle(CPColor.consoleDim)
                Text(errorText)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(CPColor.consoleFaint)
                Button("Retry", action: retry)
                    .cpButton(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let text = tail.text {
            ScrollViewReader { proxy in
                ScrollView {
                    Text(text.isEmpty ? "(the log file is empty)" : text)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(CPColor.consoleDim)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(10)
                        .id("bottom")
                }
                // Tracks whether the visible area is already near the
                // bottom, so a fresh tail only auto-scrolls if the user
                // hasn't scrolled up to read older lines -- matches the
                // web source's `stick.current` ref exactly, just backed
                // by the real geometry-change API instead of a manual
                // onScroll handler.
                .onScrollGeometryChange(for: ScrollFollow.self) { geo in
                    ScrollFollow(offsetY: geo.contentOffset.y,
                                 nearBottom: geo.contentOffset.y + geo.containerSize.height >= geo.contentSize.height - 40)
                } action: { old, new in
                    // Same rule as the live console: only an upward scroll
                    // by you stops following.
                    if new.nearBottom { stickToBottom = true } else if new.offsetY < old.offsetY - 1 { stickToBottom = false }
                }
                .onChange(of: tail.text) {
                    if stickToBottom { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
