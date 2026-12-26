import XCTest
import SwiftUI
@testable import craftpanel_Swift

/// The parts of the shared controls that can be wrong without anybody seeing it in a picture.
final class ControlRulesTests: XCTestCase {
    func testCornerGame() {
        func row(_ i: Int, _ n: Int, _ on: Int?) -> [CGFloat] { let c = CPCorners.row(i, of: n, chosen: on); return [c.left, c.right] }
        XCTAssertEqual((0..<4).map { row($0, 4, 1) }, [[20, 14], [20, 20], [14, 6], [6, 20]])
        XCTAssertEqual((0..<3).map { row($0, 3, nil) }, [[20, 6], [6, 6], [6, 20]])
        XCTAssertEqual(row(0, 1, 0), [20, 20])
    }

    func testExampleTextIsPalerThanTypedText() {
        XCTAssertEqual(CPToken(0xFFFFFF, 0.5).on(CPToken(0x000000)), CPToken(0x808080))
        XCTAssertEqual(CPToken(0x123456).on(CPToken(0xFFFFFF)), CPToken(0x123456))
        for p in [CPPalette.dark, .light] {
            XCTAssertEqual(p.placeholder.alpha, 1, "a prompt is drawn twice, so see-through grey would come out too strong")
            let paper = Int(p.field.on(p.solid).rgb & 0xFF), ink = Int(p.ink.rgb & 0xFF), example = Int(p.placeholder.rgb & 0xFF)
            XCTAssertEqual(Double(example - paper) / Double(ink - paper), 0.6, accuracy: 0.02)
        }
    }

    func testSliderKeys() {
        let r = 1024.0...16000.0   // the end is not a whole number of steps
        XCTAssertEqual(CPSlider.moved(4096, by: .rightArrow, r, 512), 4608)
        XCTAssertEqual(CPSlider.moved(4096, by: .leftArrow, r, 512), 3584)
        XCTAssertEqual(CPSlider.moved(1024, by: .leftArrow, r, 512), 1024)
        XCTAssertEqual(CPSlider.moved(15872, by: .upArrow, r, 512), 16000)
        XCTAssertEqual(CPSlider.moved(4096, by: .pageUp, r, 512), 6144)
        XCTAssertEqual(CPSlider.moved(4096, by: .home, r, 512), 1024)
        XCTAssertEqual(CPSlider.moved(4096, by: .end, r, 512), 16000)
        XCTAssertNil(CPSlider.moved(4096, by: "x", r, 512))
        XCTAssertEqual(CPSlider.fraction(9, 5...5), 0, "an empty range must not divide by zero")
    }

    func testMenuKeysSkipWhatCannotBeChosen() {
        let usable = [false, true, false, true]
        XCTAssertEqual(CPMenuKeys.move(nil, 1, usable: usable), 1)
        XCTAssertEqual(CPMenuKeys.move(1, 1, usable: usable), 3)
        XCTAssertEqual(CPMenuKeys.move(3, 1, usable: usable), 1)
        XCTAssertEqual(CPMenuKeys.move(nil, -1, usable: usable), 3)
        XCTAssertNil(CPMenuKeys.move(nil, 1, usable: [false, false]))
        XCTAssertNil(CPMenuKeys.move(0, 1, usable: []))
    }

    func testTypingFindsALine() {
        let titles = ["Peaceful", "Easy", "Normal", "Hard"]
        XCTAssertEqual(CPMenuKeys.find("n", in: titles, usable: [true, true, true, true]), 2)
        XCTAssertEqual(CPMenuKeys.find("ha", in: titles, usable: [true, true, true, true]), 3)
        XCTAssertNil(CPMenuKeys.find("n", in: titles, usable: [true, true, false, true]))
    }

    func testDialogRingGoesRound() {
        XCTAssertEqual(CPDialogKeys.move(2, 1, 3), 0)
        XCTAssertEqual(CPDialogKeys.move(0, -1, 3), 2)
    }

    func testPermissionWords() {
        XCTAssertEqual(PermissionWords.title("Survival SMP"), "Open Survival SMP to the internet?")
        XCTAssertTrue(PermissionWords.message.contains("bore.pub"))
        XCTAssertTrue(PermissionWords.message.contains("all your Java servers"), "Allow is wider than the server in the title, so it must say so")
    }
}

/// Presses real keys on the real windows (kept far off screen), with macOS's "Keyboard navigation" as it is on this Mac.
@MainActor
final class DialogKeyboardTests: XCTestCase {
    private var window: NSWindow!

    private final class KeyWindow: NSWindow { override var canBecomeKey: Bool { true }; override var isKeyWindow: Bool { true } }

    private func show<V: View>(_ view: V) async {
        window = KeyWindow(contentRect: NSRect(x: -6000, y: -6000, width: 420, height: 460), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view.cpControls())
        window.makeKeyAndOrderFront(nil)
        try? await Task.sleep(for: .milliseconds(400))
    }
    override func tearDown() async throws { window?.close(); window = nil }

    private func press(_ chars: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) async {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            window.sendEvent(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                              context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)!)
        }
        try? await Task.sleep(for: .milliseconds(60))
    }

    private func question(_ answer: @escaping (PermissionRules.Reply) -> Void) -> some View {
        TunnelQuestionView(question: .init(serverID: UUID(), serverName: "Survival SMP", automatic: true, open: {}), answer: answer)
    }

    func testNothingBehindThePinIsBuiltUntilItIsUnlocked() async {
        var built = 0
        func gate(_ open: Bool) -> some View { LockGate(unlocked: open, onUnlock: {}) { Text("Settings").onAppear { built += 1 } } }
        await show(gate(false)); XCTAssertEqual(built, 0, "the Settings window must not show anything before the PIN")
        window.close()
        await show(gate(true)); XCTAssertEqual(built, 1)
    }

    /// The Settings window holds the tunnel switch, so it needs the same lock as the main window.
    func testEveryWindowWithSettingsIsBehindTheLock() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("craftpanel-Swift/craftpanel_SwiftApp.swift")
        let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: .newlines)
        for name in ["ServerListView(", "AppSettingsView("] {
            let at = lines.indices.filter { lines[$0].contains(name) }
            XCTAssertFalse(at.isEmpty, name)
            for i in at { XCTAssertTrue(lines[max(0, i - 1)...i].contains { $0.contains("LockGate(") }, "\(name)…) stands outside the lock") }
        }
    }

    /// A yes/no flag that several actions set can't tell which button was pressed, and then the wrong one spins
    /// (a restore made "Back Up Now" look busy). Such a page needs a value that names the action.
    func testARingNeverFollowsAFlagThatSeveralActionsShare() throws {
        let views = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("craftpanel-Swift/Views")
        var rings = 0
        for file in try FileManager.default.contentsOfDirectory(at: views, includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in text.matches(of: /busy: ([a-zA-Z]+)\)/) where text.contains("@State private var \(match.1) = false") {
                rings += 1
                let sets = text.components(separatedBy: .newlines).filter { $0.contains("\(match.1) = true") }.count
                XCTAssertLessThanOrEqual(sets, 1, "\(file.lastPathComponent): \(match.1) is set by \(sets) actions")
            }
        }
        XCTAssertGreaterThan(rings, 5, "the search itself must find the buttons")
    }

    func testABusyButtonCantBePressedAndIsWiderByTheRing() async {
        var pressed = 0; var widths: [Bool: CGFloat] = [:]
        for busy in [false, true] {
            await show(Button("Save") { pressed += 1 }.cpButton(.primary, busy: busy).keyboardShortcut(.defaultAction)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { widths[busy] = $0 })
            await press("\r", 36)
            window.close()
        }
        XCTAssertEqual(pressed, 1, "only the button that isn't busy")
        XCTAssertEqual((widths[true] ?? 0) - (widths[false] ?? 0), 24, accuracy: 0.6, "16 for the ring and 8 between")
    }

    func testReturnOnTheOpenWindowMeansNo() async {
        var got: [PermissionRules.Reply] = []
        await show(question { got.append($0) })
        await press("\r", 36)
        XCTAssertEqual(got, [.deny], "a quick Return must never open the server")
    }

    func testEscapeMeansNoAndCountsOnce() async {
        var got: [PermissionRules.Reply] = []
        await show(question { got.append($0) })
        await press("\u{1b}", 53)
        await press("\u{1b}", 53)
        XCTAssertEqual(got, [.deny])
    }

    func testArrowsReachEveryAnswer() async {
        var got: [PermissionRules.Reply] = []
        await show(question { got.append($0) })
        await press("\u{F700}", 126, .function)   // up, from "Don't allow" to "Only this time"
        await press(" ", 49)
        XCTAssertEqual(got, [.once])
    }

    func testTabReachesAllowEvenWithKeyboardNavigationOff() async {
        var got: [PermissionRules.Reply] = []
        await show(question { got.append($0) })
        await press("\t", 48)                      // round to the first
        await press("\r", 36)
        XCTAssertEqual(got, [.allow])
    }

    func testDeletingStartsOnCancel() async {
        var got: [String] = []
        await show(CPDialog(title: "Delete it?", message: "", buttons: [CPDialogButton(title: "Cancel") { got.append("cancel") },
                                                                        CPDialogButton(title: "Delete", variant: .danger) { got.append("delete") }], cancel: 0, first: 0))
        await press("\r", 36)
        XCTAssertEqual(got, ["cancel"])
    }

    func testPromptTakesTextAndReturn() async {
        final class Box { var name = ""; var got: [Bool] = [] }
        struct Host: View {
            let box: Box
            @State var name = ""
            var body: some View {
                CPPrompt(title: "New folder", label: "Name", text: $name, verb: "Create") { box.got.append($0) }.onChange(of: name) { _, n in box.name = n }
            }
        }
        let box = Box()
        await show(Host(box: box))
        let editor = window.firstResponder as? NSTextView
        XCTAssertNotNil(editor, "the field takes the keyboard as soon as the window opens, not \(String(describing: window.firstResponder)) key \(window.isKeyWindow)")
        await press("\r", 36)
        XCTAssertEqual(box.got, [], "an empty name is not accepted")
        // Typing goes through the input system, which a test that isn't the front app doesn't get; the field editor's own entry does the same.
        (window.firstResponder as? NSTextView)?.insertText("world", replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(box.name, "world")
        await press("\r", 36)
        XCTAssertEqual(box.got, [true])
    }

    func testSliderMovesWithTheArrowKeys() async {
        var v = 4096.0
        struct Host: View {
            @State var value: Double
            let changed: (Double) -> Void
            @FocusState var on: Bool
            var body: some View {
                CPSlider(value: $value, range: 1024...8192, step: 512, label: "Memory").focused($on).padding(40)
                    .onAppear { on = true }.onChange(of: value) { _, n in changed(n) }
            }
        }
        await show(Host(value: v) { v = $0 })
        await press("\u{F703}", 124, .function)
        await press("\u{F703}", 124, .function)
        XCTAssertEqual(v, 5120)
        await press("\u{F702}", 123, .function)
        XCTAssertEqual(v, 4608)
    }

    func testMenuOpensChoosesAndCloses() async {
        final class Box { var picked = "" ; var closed = 0 }
        let box = Box()
        await show(Color.clear)
        let anchor = window.contentView!
        func open() {
            CPMenuWindow.show(["Peaceful", "Easy", "Normal", "Hard"].map { t in CPMenuItem(title: t, chosen: t == "Easy") { box.picked = t } }, under: anchor) { box.closed += 1 }
        }
        func key(_ chars: String, _ code: UInt16) {
            NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                             characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)!)
        }
        open()
        key("\u{F701}", 125); key("\r", 36)
        XCTAssertEqual(box.picked, "Normal"); XCTAssertEqual(box.closed, 1)
        open(); key("h", 4); key("\r", 36)
        XCTAssertEqual(box.picked, "Hard")
        open(); key("\u{1b}", 53)
        XCTAssertEqual(box.picked, "Hard"); XCTAssertEqual(box.closed, 3)
    }

    private func press(_ chars: String, _ code: UInt16, in w: NSWindow) {
        NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil,
                                         characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)!)
    }

    private func field(in w: NSWindow) -> NSView {
        let v = NSView(frame: NSRect(x: 20, y: 20, width: 260, height: 40))
        w.contentView!.addSubview(v)
        return v
    }

    func testALongListStaysOnScreen() async throws {
        let w = KeyWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        defer { w.close() }
        let field = field(in: w)
        let screen = try XCTUnwrap(NSScreen.main).visibleFrame
        var closed = 0, picked = ""
        func open() throws -> NSRect {
            CPMenuWindow.show((1...60).map { n in CPMenuItem(title: "Line \(n)") { picked = "Line \(n)" } }, under: field) { closed += 1 }
            return try XCTUnwrap(w.childWindows?.last).frame.insetBy(dx: CPMenuWindow.margin, dy: CPMenuWindow.margin)
        }
        func at() -> NSRect { w.convertToScreen(field.convert(field.bounds, to: nil)) }

        w.setFrameOrigin(NSPoint(x: screen.midX, y: screen.minY + 4))
        let low = try open()
        XCTAssertEqual(low.minY, at().maxY + 6, accuracy: 1, "no room below, so it opens above the field")
        XCTAssertTrue(screen.contains(low), "\(low) in \(screen)")
        XCTAssertLessThanOrEqual(low.height, 340)
        XCTAssertEqual(low.width, 260, accuracy: 1, "as wide as the field")
        press("\u{F72B}", 119, in: w)      // End
        press("\r", 36, in: w)
        XCTAssertEqual(picked, "Line 60"); XCTAssertEqual(closed, 1)

        w.setFrameOrigin(NSPoint(x: screen.midX, y: screen.maxY - w.frame.height - 4))
        XCTAssertEqual(try open().maxY, at().minY - 6, accuracy: 1, "room below, so under the field")
        w.setFrameOrigin(NSPoint(x: screen.midX, y: screen.midY))
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(closed, 2, "it does not hang in the air when its window moves")
    }

    func testAListInASheetTakesTheKeysAndGoesAwayWithTheSheet() async throws {
        await show(Color.clear)
        let sheet = KeyWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        sheet.isReleasedWhenClosed = false
        let field = field(in: sheet)
        window.beginSheet(sheet) { _ in }
        try await Task.sleep(for: .milliseconds(600))        // it slides in
        var closed = 0, picked = ""
        func open() { CPMenuWindow.show(["Easy", "Hard"].map { t in CPMenuItem(title: t) { picked = t } }, under: field) { closed += 1 } }
        open()
        XCTAssertEqual(sheet.childWindows?.count, 1, "it belongs to the sheet, so it lies above it")
        press("h", 4, in: sheet); press("\r", 36, in: sheet)
        XCTAssertEqual(picked, "Hard"); XCTAssertEqual(closed, 1)
        XCTAssertNotNil(window.attachedSheet, "Return chose a line; it did not press the sheet's own button")
        open(); press("\u{1b}", 53, in: sheet)
        XCTAssertEqual(closed, 2); XCTAssertNotNil(window.attachedSheet, "Esc closes the list and not the sheet")
        open()
        window.endSheet(sheet); sheet.close()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(closed, 3)
    }

    /// The click that closes a menu does nothing else, like a system menu; a click inside it goes to its line.
    func testClickOutsideOnlyClosesTheMenu() async throws {
        await show(Color.clear)
        var closed = 0
        CPMenuWindow.show([CPMenuItem(title: "One") {}], under: window.contentView!) { closed += 1 }
        let menu = try XCTUnwrap(window.childWindows?.last)
        func click(_ w: NSWindow) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                NSApp.sendEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: 3, y: 3), modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
            }
        }
        click(menu); XCTAssertEqual(closed, 0)
        click(window); XCTAssertEqual(closed, 1)
    }
}
