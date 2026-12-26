import SwiftUI
import AppKit

/// Short notices at the bottom of the window: copied, saved, a player joined. One at a time, like just UI's Toaster: a
/// new one takes the place of the old one. Only an error is protected: it stays its full time, and what comes after it
/// waits, so "Copied" can't hide a problem nobody has read yet.
@MainActor @Observable
final class Toasts {
    static let shared = Toasts()

    struct Item: Identifiable, Equatable {
        let id = UUID()
        let title: String
        let detail: String
        let symbol: String
        let isError: Bool
        /// A player notice: the button opens this server's Chat.
        var serverID: UUID?
        var seconds: Double { isError ? 8 : 5 }
    }

    private(set) var current: Item?
    /// The newest notice that came while an error was on screen.
    private(set) var next: Item?
    @ObservationIgnored private var timer: Task<Void, Never>?

    func show(_ title: String, detail: String = "", symbol: String = "check-circle", error: Bool = false, serverID: UUID? = nil) {
        let item = Item(title: title, detail: detail, symbol: symbol, isError: error, serverID: serverID)
        if let current, current.isError, !error { next = item } else { put(item) }
    }

    func error(_ title: String, detail: String = "") {
        show(title, detail: detail, symbol: "alert-octagon", error: true)
    }

    func dismiss(_ id: UUID) {
        guard current?.id == id else { return }
        timer?.cancel()
        let waiting = next
        next = nil
        if let waiting { put(waiting) } else { current = nil }
    }

    private func put(_ item: Item) {
        current = item
        if item.isError { next = nil }
        timer?.cancel()
        guard !isRunningUnitTests else { return }
        AccessibilityNotification.Announcement([item.title, item.detail].filter { !$0.isEmpty }.joined(separator: ". ")).post()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(item.seconds))
            if !Task.isCancelled { self?.dismiss(item.id) }
        }
    }

    /// Puts text on the clipboard and says so.
    func copy(_ text: String, what: String, detail: String = "") {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        show("\(what) copied", detail: detail, symbol: "copy")
    }
}
