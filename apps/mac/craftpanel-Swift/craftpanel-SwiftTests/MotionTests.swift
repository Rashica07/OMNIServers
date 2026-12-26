import AppKit
import Foundation
import SwiftUI
import Testing
@testable import craftpanel_Swift

/// What moves (docs/design.md, section 4), and the window buttons macOS draws.
@MainActor struct MotionTests {
    @Test func theShakeMovesAndEndsWhereItBegan() {
        let size = CGSize(width: 200, height: 100)
        func x(_ n: CGFloat) -> CGFloat { ShakeEffect(shakes: n).effectValue(size: size).m31 }
        #expect(abs(x(0)) < 0.001)
        #expect(abs(x(0.125) - 6) < 0.001)
        #expect(abs(x(0.375) + 6) < 0.001)
        #expect(abs(x(1)) < 0.001)
        #expect(abs(x(2)) < 0.001)
    }

    /// A toolbar on the main window moves macOS's buttons 10 points in and down, so only sheets may have one.
    @Test func noPageAddsAToolbarToTheMainWindow() throws {
        let app = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "craftpanel-Swift")
        let files = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)!.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        #expect(files.count > 50)
        var found: [String: Int] = [:]
        for file in files {
            let n = try String(contentsOf: file, encoding: .utf8).components(separatedBy: ".toolbar {").count - 1
            if n > 0 { found[file.lastPathComponent] = n }
        }
        // The text editor of Files and the two name questions of Worlds: all three are sheets.
        #expect(found == ["FilesView.swift": 1, "WorldsView.swift": 2])
    }

    /// The traffic lights are the system's own: no window of the app moves, resizes or re-homes them.
    @Test func theWindowButtonsAreTheSystemsOwn() throws {
        let plain = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: true)
        plain.isReleasedWhenClosed = false
        defer { plain.close() }
        let want = try #require(plain.standardWindowButton(.closeButton))

        let main = NSApp.windows.filter { $0.standardWindowButton(.closeButton) != nil && $0 !== plain && $0.isVisible }
        #expect(!main.isEmpty, "no window of the app is open, so nothing was checked: \(NSApp.windows.map { "\(type(of: $0)) \($0.isVisible)" })")
        if let dir = ProcessInfo.processInfo.environment["CP_SNAPSHOT_DIR"], let window = main.first, let frame = window.contentView?.superview,
           let picture = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
            frame.cacheDisplay(in: frame.bounds, to: picture)
            try picture.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appending(path: "window-frame.png"))
        }
        for window in main {
            let close = try #require(window.standardWindowButton(.closeButton))
            #expect(close.frame.size == want.frame.size, "\(window.title): \(close.frame.size)")
            // where it stands inside the title bar: the same from the left edge in every window
            #expect(close.frame.origin.x == want.frame.origin.x, "\(window.title): x \(close.frame.origin.x)")
        }
    }
}
