import SwiftUI

/// One answer in a small window.
struct CPDialogButton {
    let title: String
    var variant: CPButtonVariant = .secondary
    let action: () -> Void
}

/// The justOS question window: an icon, one question, a short explanation, and the answers. Two answers share the row;
/// three are stacked, like the permission window in justOS.
///
/// It handles the keyboard itself, because macOS only lets Tab reach buttons when "Keyboard navigation" is switched on.
/// The arrows and Tab move the ring, Return and Space press, Esc is always the careful answer.
struct CPDialog<Extra: View>: View {
    var icon: String?
    /// The app's own icon with `icon` as a small badge on it: the app itself is asking for a permission.
    var fromApp = false
    var tone: CPTone = .neutral
    let title: String
    let message: String
    let buttons: [CPDialogButton]
    /// The careful answer: where Esc goes.
    let cancel: Int
    /// Where the ring starts, and so what Return does.
    let first: Int
    @ViewBuilder var extra: () -> Extra

    @State private var current: Int?
    @State private var answered = false
    @FocusState private var focused: Bool

    private var stacked: Bool { buttons.count > 2 }
    private var ring: Int { current ?? first }

    var body: some View {
        VStack(spacing: 0) {
            if let icon { picture(icon).padding(.bottom, 16) }
            Text(title)
                .font(CPFont.text(17, weight: .bold)).foregroundStyle(CPColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(CPFont.text(13)).foregroundStyle(CPColor.inkDim)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            extra().padding(.top, 16)
            answers.padding(.top, 20)
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(width: stacked ? 360 : 400)
        // The keys are heard beside the buttons, not around them: inside a focused area every button would think it is
        // the focused one and draw its ring.
        .background {
            Color.clear
                .focusable(true, interactions: .edit)
                .focused($focused)
                .focusEffectDisabled()
                .onAppear { focused = true }
                .onKeyPress(phases: .down) { key($0) }
                .onExitCommand { press(cancel) }
                .accessibilityHidden(true)
        }
        .background(CPColor.solid)
        .interactiveDismissDisabled()
    }

    private var answers: some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            ForEach(buttons.indices, id: \.self) { i in
                Button(buttons[i].title) { press(i) }
                    .cpButton(buttons[i].variant, block: true)
                    .focusable(false)
                    .cpFocusRing(CPPill, on: i == ring)
            }
        }
    }

    @ViewBuilder private func picture(_ icon: String) -> some View {
        if fromApp {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                .overlay(alignment: .bottomTrailing) {
                    Image(icon: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(CPColor.solid)
                        .frame(width: 28, height: 28).background(CPColor.ink, in: Circle())
                        .overlay(Circle().strokeBorder(CPColor.solid, lineWidth: 2))
                        .offset(x: 6, y: 6)
                }
                .accessibilityHidden(true)
        } else {
            Image(icon: icon).font(.system(size: 30)).foregroundStyle(tone == .neutral ? CPColor.inkDim : tone.fg).accessibilityHidden(true)
        }
    }

    private func press(_ i: Int) {
        guard !answered else { return }   // Esc can arrive twice, as a key and as a command
        answered = true
        buttons[i].action()
    }

    private func key(_ k: KeyPress) -> KeyPress.Result {
        switch k.key {
        case .escape: press(cancel)
        case .return, .space: press(ring)
        case .upArrow, .leftArrow: current = CPDialogKeys.move(ring, -1, buttons.count)
        case .downArrow, .rightArrow: current = CPDialogKeys.move(ring, 1, buttons.count)
        case .tab: current = CPDialogKeys.move(ring, k.modifiers.contains(.shift) ? -1 : 1, buttons.count)
        case "\u{19}": current = CPDialogKeys.move(ring, -1, buttons.count)   // shift + tab arrives as "back tab"
        default: return .ignored
        }
        return .handled
    }
}

nonisolated enum CPDialogKeys {
    /// Round and round, so no answer is ever out of reach.
    static func move(_ from: Int, _ by: Int, _ count: Int) -> Int { count == 0 ? 0 : (from + by + count) % count }
}

extension CPDialog where Extra == EmptyView {
    init(icon: String? = nil, fromApp: Bool = false, tone: CPTone = .neutral, title: String, message: String,
         buttons: [CPDialogButton], cancel: Int, first: Int) {
        self.init(icon: icon, fromApp: fromApp, tone: tone, title: title, message: message, buttons: buttons, cancel: cancel, first: first) { EmptyView() }
    }
}

// MARK: - "Are you sure?"

extension View {
    /// A question that names the thing, then Cancel and the verb. When it deletes something the ring starts on Cancel, so
    /// a quick Return can't do harm.
    func cpConfirm(_ shown: Binding<Bool>, icon: String? = nil, title: String, message: String,
                   verb: String, danger: Bool = false, cancel: String = "Cancel", action: @escaping () -> Void) -> some View {
        sheet(isPresented: shown) {
            CPDialog(icon: icon, tone: danger ? .bad : .neutral, title: title, message: message, buttons: [
                CPDialogButton(title: cancel) { shown.wrappedValue = false },
                CPDialogButton(title: verb, variant: danger ? .danger : .primary) { shown.wrappedValue = false; action() },
            ], cancel: 0, first: danger ? 0 : 1)
        }
    }

    /// The same, for a thing chosen from a list: asks while `item` is set.
    func cpConfirm<T>(_ item: Binding<T?>, icon: String? = nil, title: @escaping (T) -> String, message: @escaping (T) -> String,
                      verb: String, danger: Bool = false, cancel: String = "Cancel", action: @escaping (T) -> Void) -> some View {
        sheet(isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })) {
            if let value = item.wrappedValue {
                CPDialog(icon: icon, tone: danger ? .bad : .neutral, title: title(value), message: message(value), buttons: [
                    CPDialogButton(title: cancel) { item.wrappedValue = nil },
                    CPDialogButton(title: verb, variant: danger ? .danger : .primary) { item.wrappedValue = nil; action(value) },
                ], cancel: 0, first: danger ? 0 : 1)
            }
        }
    }

    /// One place on a page for all its delete and restore questions: asks while `item` is set, then does it.
    func cpAsk(_ item: Binding<CPAsk?>) -> some View {
        sheet(item: item) { ask in
            CPDialog(icon: ask.question.icon, tone: .bad, title: ask.question.title, message: ask.question.message, buttons: [
                CPDialogButton(title: "Cancel") { item.wrappedValue = nil },
                CPDialogButton(title: ask.question.verb, variant: .danger) { item.wrappedValue = nil; ask.yes() },
            ], cancel: 0, first: 0)
        }
    }

    /// The question before something new is allowed (docs/design.md, section 9): "Don't allow" has the focus, and Esc
    /// means the same.
    func cpGrant(_ item: Binding<PageGrant?>) -> some View {
        sheet(item: item) { grant in
            CPDialog(icon: grant.ask.icon, fromApp: true, title: grant.ask.title, message: grant.ask.message, buttons: [
                CPDialogButton(title: "Allow", variant: .primary) { item.wrappedValue = nil; grant.allow() },
                CPDialogButton(title: "Don’t allow") { item.wrappedValue = nil },
            ], cancel: 1, first: 1)
        }
    }

    /// Asks for one line of text.
    func cpPrompt(_ shown: Binding<Bool>, icon: String? = nil, title: String, label: String, text: Binding<String>,
                  verb: String, action: @escaping () -> Void) -> some View {
        sheet(isPresented: shown) {
            CPPrompt(icon: icon, title: title, label: label, text: text, verb: verb) { ok in
                shown.wrappedValue = false
                if ok { action() }
            }
        }
    }
}

struct CPPrompt: View {
    var icon: String?
    let title: String
    let label: String
    @Binding var text: String
    let verb: String
    let done: (Bool) -> Void
    @FocusState private var typing: Bool

    private var empty: Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                if let icon { Image(icon: icon).font(.system(size: 20)).foregroundStyle(CPColor.inkDim) }
                Text(title).font(CPFont.text(17, weight: .bold)).foregroundStyle(CPColor.ink).accessibilityAddTraits(.isHeader)
            }
            CPField(label: label) {
                TextField("", text: $text).textFieldStyle(.cp).focused($typing).onSubmit { if !empty { done(true) } }
            }
            HStack(spacing: 10) {
                Button("Cancel") { done(false) }.cpButton(block: true).keyboardShortcut(.cancelAction)
                Button(verb) { done(true) }.cpButton(.primary, block: true).disabled(empty)
            }
        }
        .padding(24)
        .frame(width: 400)
        .background(CPColor.solid)
        .onAppear { DispatchQueue.main.async { typing = true } }   // a moment later: a text field ignores it while it is appearing
    }
}

// MARK: - Permission: open to the internet

/// The question before a server is opened to the internet (docs/design.md, section 9). The Windows/Linux app shows the
/// same words.
struct TunnelQuestionView: View {
    let question: TunnelPermission.Question
    var answer: (PermissionRules.Reply) -> Void

    var body: some View {
        CPDialog(icon: "globe", fromApp: true,
                 title: PermissionWords.title(question.serverName),
                 message: PermissionWords.message,
                 buttons: [
                    CPDialogButton(title: "Allow", variant: .primary) { answer(.allow) },
                    CPDialogButton(title: "Only this time") { answer(.once) },
                    CPDialogButton(title: "Don’t allow") { answer(.deny) },
                 ], cancel: 2, first: 2)
    }
}

nonisolated enum PermissionWords {
    static func title(_ server: String?) -> String {
        server.map { "Open \($0) to the internet?" } ?? "Open your Java servers to the internet?"
    }
    static let message = "Friends anywhere can then join with a link. It goes through bore.pub, a free public service. “Allow” counts for all your Java servers. You can change it in Settings, Privacy."
}

/// A question on screen and what a yes does.
struct CPAsk: Identifiable {
    let id = UUID()
    let question: Question
    let yes: () -> Void
}
