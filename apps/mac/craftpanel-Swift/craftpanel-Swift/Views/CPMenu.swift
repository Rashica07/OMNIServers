import SwiftUI
import AppKit

/// One line of a menu.
struct CPMenuItem {
    var title = ""
    var icon: String?
    var danger = false
    var disabled = false
    /// The current choice of a `CPSelect`.
    var chosen = false
    var separator = false
    var action: () -> Void = {}

    static var line: CPMenuItem { CPMenuItem(disabled: true, separator: true) }
}

/// Which line the keyboard is on. Plain numbers, so it can be tested.
nonisolated enum CPMenuKeys {
    /// The next line that can be chosen, skipping separators and grey ones, round and round.
    static func move(_ from: Int?, _ by: Int, usable: [Bool]) -> Int? {
        guard usable.contains(true) else { return nil }
        var i = from ?? (by > 0 ? -1 : usable.count)
        repeat { i = (i + by + usable.count) % usable.count } while !usable[i]
        return i
    }

    /// Typing jumps to the first line that starts with it.
    static func find(_ typed: String, in titles: [String], usable: [Bool]) -> Int? {
        titles.indices.first { usable[$0] && titles[$0].range(of: typed, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil }
    }
}

// MARK: - The floating list

@MainActor @Observable
private final class CPMenuModel {
    let items: [CPMenuItem]
    var current: Int?
    var choose: (Int) -> Void = { _ in }
    /// Set by the keyboard, not by the mouse, so hovering never scrolls the list away from the pointer.
    var scrollTo: Int?
    init(_ items: [CPMenuItem]) { self.items = items; current = items.firstIndex { $0.chosen }; scrollTo = current }
    var usable: [Bool] { items.map { !$0.disabled } }
}

/// The menu's look: a nearly solid sheet of glass with rounded rows. Also drawn on its own in the picture tests.
struct CPMenuList: View {
    let items: [CPMenuItem]
    let current: Int?
    var hover: (Int) -> Void = { _ in }
    var choose: (Int) -> Void = { _ in }

    static let row: CGFloat = 36, line: CGFloat = 9, inset: CGFloat = 6
    static func height(_ items: [CPMenuItem]) -> CGFloat { items.reduce(inset * 2) { $0 + ($1.separator ? line : row) } }

    var body: some View {
        let ticks = items.contains { $0.chosen }
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                let item = items[i]
                if item.separator {
                    Rectangle().fill(CPColor.line).frame(height: 1).padding(.horizontal, 10).frame(height: Self.line)
                } else {
                    Button { choose(i) } label: {
                        HStack(spacing: 10) {
                            if ticks { Image(icon: "check").font(.system(size: 14, weight: .semibold)).opacity(item.chosen ? 1 : 0) }
                            if let icon = item.icon { Image(icon: icon).font(.system(size: 16)).frame(width: 18) }
                            Text(item.title).font(CPFont.text(13, weight: item.chosen ? .semibold : .regular)).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(item.danger ? CPColor.badSoft : CPColor.ink)
                        .padding(.horizontal, 12)
                        .frame(height: Self.row).frame(maxWidth: .infinity)
                        .background(i == current ? CPColor.surface4 : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .background(HoverSensor { hover(i) })
                        .opacity(item.disabled ? 0.4 : 1)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(item.disabled)
                    .accessibilityAddTraits(item.chosen ? .isSelected : [])
                }
            }
        }
        .padding(Self.inset)
    }
}

private struct CPMenuWindowContent: View {
    let model: CPMenuModel
    let height: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: CPControl.menuRadius, style: .continuous)
        ScrollViewReader { proxy in
            ScrollView {
                CPMenuList(items: model.items, current: model.current, hover: { model.current = $0 }, choose: model.choose)
                    .background { VStack(spacing: 0) { ForEach(model.items.indices, id: \.self) { i in
                        Color.clear.frame(height: model.items[i].separator ? CPMenuList.line : CPMenuList.row).id(i)
                    } }.padding(CPMenuList.inset) }
            }
            .scrollIndicators(CPMenuList.height(model.items) > height ? .automatic : .never)
            .onAppear { if let i = model.scrollTo { proxy.scrollTo(i, anchor: .center) } }
            .onChange(of: model.scrollTo) { _, i in if let i { proxy.scrollTo(i) } }
        }
        .frame(height: height)
        .background(CPColor.overlay, in: shape).background(CPColor.solid, in: shape)      // overlay lets 4% through, and words behind it would show
        .clipShape(shape)
        .overlay(shape.strokeBorder(CPColor.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.28), radius: 7, y: 6)      // 14 px blur on the web is radius 7 here
        .padding(CPMenuWindow.margin)
    }
}

/// Notices the pointer even though the menu's window never becomes the active one.
private struct HoverSensor: NSViewRepresentable {
    let entered: () -> Void
    func makeNSView(context: Context) -> Sensor { Sensor() }
    func updateNSView(_ v: Sensor, context: Context) { v.entered = entered }

    final class Sensor: NSView {
        var entered: () -> Void = {}
        override func updateTrackingAreas() {
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
            super.updateTrackingAreas()
        }
        override func mouseEntered(with event: NSEvent) { entered() }
        override func mouseMoved(with event: NSEvent) { entered() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// Opens a menu next to a button. The window it came from keeps the keyboard; while the menu is open its keys come here.
@MainActor
final class CPMenuWindow {
    static let margin: CGFloat = 20
    private static var open: CPMenuWindow?

    private final class Panel: NSPanel { override var canBecomeKey: Bool { false } }
    private final class Host<V: View>: NSHostingView<V> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }

    private let panel: Panel
    private let model: CPMenuModel
    private weak var parent: NSWindow?
    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []
    private let closed: () -> Void
    private var typed = "", typedAt = Date.distantPast

    static func show(_ items: [CPMenuItem], under anchor: NSView, alignRight: Bool = false, closed: @escaping () -> Void) {
        open?.close()
        guard let window = anchor.window, !items.isEmpty else { return closed() }
        open = CPMenuWindow(items, anchor: anchor, window: window, alignRight: alignRight, closed: closed)
    }

    private init(_ items: [CPMenuItem], anchor: NSView, window: NSWindow, alignRight: Bool, closed: @escaping () -> Void) {
        model = CPMenuModel(items)
        parent = window
        self.closed = closed
        let at = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let screen = (window.screen ?? NSScreen.main)?.visibleFrame ?? at
        let natural = NSHostingView(rootView: CPMenuList(items: items, current: nil).fixedSize()).fittingSize.width
        let width = min(max(at.width, natural, 160), 420)
        let below = at.minY - screen.minY - 14, above = screen.maxY - at.maxY - 14
        let wanted = min(CPMenuList.height(items), 340)
        let under = below >= wanted || below >= above
        let height = min(wanted, max(80, under ? below : above))
        let m = Self.margin
        var x = alignRight ? at.maxX - width : at.minX
        x = min(max(x, screen.minX + 6), screen.maxX - width - 6)
        let y = under ? at.minY - 6 - height : at.maxY + 6
        panel = Panel(contentRect: NSRect(x: x - m, y: y - m, width: width + 2 * m, height: height + 2 * m),
                      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.appearance = window.effectiveAppearance
        panel.contentView = Host(rootView: CPMenuWindowContent(model: model, height: height).frame(width: width + 2 * m))
        model.choose = { [weak self] in self?.choose($0) }

        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.alphaValue = still ? 1 : 0
        window.addChildWindow(panel, ordered: .above)
        if !still { NSAnimationContext.runAnimationGroup { $0.duration = 0.14; panel.animator().alphaValue = 1 } }

        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) ?? false } ? nil : event
        }
        let c = NotificationCenter.default
        for (name, object) in [(NSWindow.didResizeNotification, window), (NSWindow.didMoveNotification, window), (NSWindow.willCloseNotification, window),
                               (NSWindow.didResignKeyNotification, window), (NSApplication.didResignActiveNotification, NSApp as AnyObject)] as [(Notification.Name, AnyObject)] {
            observers.append(c.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.close() } })
        }
    }

    /// True = used up here.
    private func handle(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else {
            if event.window === panel { return false }
            close()        // like a system menu: the click that closes it does nothing else
            return true
        }
        if event.modifierFlags.contains(.command) { close(); return false }
        switch event.keyCode {
        case 53: close()                                   // Esc
        case 125: step(1)                                  // down
        case 126: step(-1)                                 // up
        case 48: step(event.modifierFlags.contains(.shift) ? -1 : 1)
        case 115: model.current = nil; step(1)             // Home
        case 119: model.current = nil; step(-1)            // End
        case 36, 76, 49: if let i = model.current { choose(i) }
        default:
            guard let c = event.characters, !c.isEmpty, c.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) && $0.value < 0xF700 }) else { return true }
            typed = Date().timeIntervalSince(typedAt) > 1 ? c : typed + c
            typedAt = Date()
            if let i = CPMenuKeys.find(typed, in: model.items.map(\.title), usable: model.usable) { model.current = i; model.scrollTo = i }
        }
        return true
    }

    private func step(_ by: Int) {
        model.current = CPMenuKeys.move(model.current, by, usable: model.usable)
        model.scrollTo = model.current
    }

    private func choose(_ i: Int) {
        let item = model.items[i]
        guard !item.disabled else { return }
        close()
        item.action()
    }

    private func close() {
        guard Self.open === self || monitor != nil else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        if Self.open === self { Self.open = nil }
        let panel = panel, parent = parent
        let gone = { parent?.removeChildWindow(panel); panel.orderOut(nil) }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { gone() } else {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.17; panel.animator().alphaValue = 0 }, completionHandler: gone)
        }
        closed()
    }
}

/// Remembers which view a menu should open next to.
private struct AnchorView: NSViewRepresentable {
    final class Box { weak var view: NSView? }
    let box: Box
    func makeNSView(context: Context) -> NSView { let v = NSView(); box.view = v; return v }
    func updateNSView(_ v: NSView, context: Context) { box.view = v }
}

// MARK: - Menu button

/// A button that opens a menu. The label draws its own look.
struct CPMenuButton<Label: View>: View {
    let help: String
    var radius: CGFloat = 12
    var corners: RectangleCornerRadii?
    var alignRight = false
    let items: () -> [CPMenuItem]
    @ViewBuilder var label: () -> Label
    @State private var anchor = AnchorView.Box()
    @State private var isOpen = false

    var body: some View {
        Button { show() } label: { label().contentShape(Rectangle()) }
            .buttonStyle(CPTapStyle(hoverScale: 1, shake: false, radius: radius, corners: corners))
            .background(AnchorView(box: anchor))
            .iconHelp(help)
            .onKeyPress(.downArrow) { show(); return .handled }
            .accessibilityHint("Opens a menu")
    }

    private func show() {
        guard let view = anchor.view, !isOpen else { return }
        isOpen = true
        CPMenuWindow.show(items(), under: view, alignRight: alignRight) { isOpen = false }
    }
}

// MARK: - Choosing one of a list

/// Choose one value from a list. just UI has no such control: this is its field, with its menu glass for the list.
struct CPSelect<T: Hashable>: View {
    /// What is being chosen, for VoiceOver.
    let label: String
    @Binding var selection: T
    let options: [(value: T, title: String)]
    var placeholder = "Choose…"
    var small = false
    @State private var anchor = AnchorView.Box()
    @State private var isOpen = false
    @Environment(\.isEnabled) private var isEnabled

    private var title: String? { options.first { $0.value == selection }?.title }

    var body: some View {
        Button { show() } label: {
            HStack(spacing: 8) {
                Text(title ?? placeholder)
                    .font(CPFont.text(small ? 13 : 14)).foregroundStyle(title == nil ? CPColor.inkFaint : CPColor.ink).lineLimit(1)
                Spacer(minLength: 4)
                Image(icon: "chevron-down").font(.system(size: 14, weight: .medium)).foregroundStyle(CPColor.inkFaint)
                    .rotationEffect(.degrees(isOpen ? 180 : 0)).animation(CPMotion.hover, value: isOpen)
            }
            .padding(.leading, small ? 10 : 14).padding(.trailing, small ? 8 : 12)
            .frame(height: small ? CPControl.small : CPControl.height)
            .environment(\.isEnabled, true)   // the button style already fades it
            .modifier(CPFieldBox(focused: isOpen, radius: small ? 10 : CPControl.fieldRadius))
            .contentShape(Rectangle())
        }
        .cpPlain(radius: small ? 10 : CPControl.fieldRadius)
        .background(AnchorView(box: anchor))
        .onKeyPress(.downArrow) { show(); return .handled }
        .onKeyPress(.upArrow) { show(); return .handled }
        .accessibilityLabel(label)
        .accessibilityValue(title ?? placeholder)
        .accessibilityHint("Opens a list")
        // With VoiceOver the value can also be changed in place, without opening the list.
        .accessibilityAdjustableAction { direction in
            guard isEnabled, !options.isEmpty else { return }
            let i = options.firstIndex { $0.value == selection } ?? -1
            selection = options[min(max(i + (direction == .increment ? 1 : -1), 0), options.count - 1)].value
        }
    }

    private func show() {
        guard let view = anchor.view, !isOpen else { return }
        isOpen = true
        CPMenuWindow.show(options.map { o in
            CPMenuItem(title: o.title, chosen: o.value == selection) { selection = o.value }
        }, under: view) { isOpen = false }
    }
}

extension CPSelect where T == String {
    /// When the value itself is what people read.
    init(label: String, selection: Binding<String>, options: [String], capitalized: Bool = false, small: Bool = false) {
        self.init(label: label, selection: selection, options: options.map { ($0, capitalized ? $0.capitalized : $0) }, small: small)
    }
}
