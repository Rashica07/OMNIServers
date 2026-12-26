import AppKit
import Observation

/// The rules for opening a server to the internet, as plain functions so every case can be tested (docs/design.md, section 9).
/// `PermissionRules.cs` in the Windows/Linux app has the ones for a pressed button. That app never opens a tunnel by itself,
/// so `whenRunning` and `automatic` are only here.
nonisolated enum PermissionRules {
    enum Answer: String, Sendable { case allow, deny }
    enum Reply: Sendable { case allow, once, deny }
    enum Step: Equatable, Sendable { case go, ask, stay }

    /// After this many "Don't allow" the app stops asking until the answer is changed in Settings.
    static let refusalsBeforeSilence = 2

    struct State: Equatable, Sendable {
        /// What was answered in the window, or in Settings.
        var answer: Answer?
        var refusals = 0
        /// The "Open a free join link automatically" switch: nil = never touched.
        var automatic: Bool?

        /// Someone who switched automatic links on before this question existed has already said yes.
        var allowed: Bool { answer == .allow || (answer == nil && automatic == true) }
        /// What the switch in Settings shows: a link really opens by itself.
        var opensByItself: Bool { allowed && automatic != false }
    }

    /// A server is running and its page is open.
    static func whenRunning(_ s: State, once: Bool, refusedThisLaunch: Bool) -> Step {
        if s.automatic == false { return once ? .go : .stay }
        if once || s.allowed { return .go }
        return s.answer == .deny || refusedThisLaunch ? .stay : .ask
    }

    /// Someone pressed "Start tunnel". The automatic switch being off is no reason to refuse here.
    static func whenPressed(_ s: State, once: Bool) -> Step {
        if once || s.allowed { return .go }
        return s.answer == .deny ? .stay : .ask
    }

    static func after(_ reply: Reply, _ s: State) -> State {
        var s = s
        switch reply {
        case .allow: s.answer = .allow; s.refusals = 0
        case .once: break
        case .deny:
            s.refusals += 1
            if s.refusals >= refusalsBeforeSilence { s.answer = .deny }
        }
        return s
    }

    /// The switch in Settings. On is a yes. Off also forgets the answer, so the button asks again.
    static func afterSwitch(_ on: Bool, _ s: State) -> State {
        State(answer: on ? .allow : nil, refusals: 0, automatic: on)
    }
}

/// Asks before a server is opened to the internet, and remembers the answer. This is the app's own promise, not a lock
/// in macOS. A question never holds a server back: until it is answered the server runs with its local address only.
@MainActor @Observable
final class TunnelPermission {
    /// Tests never read or change the answer saved on this Mac.
    static let shared = TunnelPermission(defaults: isRunningUnitTests ? scratchDefaults("omni.tests.shared") : .standard)

    static func scratchDefaults(_ name: String) -> UserDefaults {
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    struct Question: Identifiable {
        let id = UUID()
        /// nil = asked once for all servers, when the app opens.
        let serverID: UUID?
        let serverName: String?
        /// Asked by the app, not by a press on a button.
        let automatic: Bool
        let open: () -> Void
    }

    private(set) var state: PermissionRules.State
    /// The question on screen now.
    private(set) var question: Question?
    /// Servers that may be open until they stop.
    private(set) var once: Set<UUID> = []
    /// "Only this time", answered for all servers at launch: until the app quits.
    private(set) var onceForAll = false
    private(set) var refusedThisLaunch = false
    /// Tunnels that close together with their server: opened by themselves, or "only this time".
    @ObservationIgnored private var untilStop: Set<UUID> = []
    /// Closed with "Stop tunnel": it doesn't come back by itself while the server runs.
    @ObservationIgnored private var closedByHand: Set<UUID> = []

    @ObservationIgnored private let defaults: UserDefaults
    /// Waits for a window that is in the way (the welcome tour, a wizard) to close.
    @ObservationIgnored private var waiting: Question?
    /// Another window is open over the main one. Replaced in tests.
    @ObservationIgnored var busy: () -> Bool = { NSApp?.windows.contains { $0.attachedSheet != nil } ?? false }
    /// Closes a server's tunnel. Replaced in tests.
    @ObservationIgnored var close: (UUID) -> Void = { TunnelManager.shared.stop(serverID: $0) }

    private enum Key { static let answer = "cp.tunnel.answer", refusals = "cp.tunnel.refusals", automatic = "cp.autoTunnel" }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        state = .init(answer: defaults.string(forKey: Key.answer).flatMap(PermissionRules.Answer.init(rawValue:)),
                      refusals: defaults.integer(forKey: Key.refusals),
                      automatic: defaults.object(forKey: Key.automatic) as? Bool)
    }

    private func allowedOnce(_ id: UUID) -> Bool { onceForAll || once.contains(id) }

    // MARK: Asking

    /// The app opened and there are Java servers. Asked before any of them needs it, so nobody is surprised later.
    func appOpened() {
        guard PermissionRules.whenRunning(state, once: onceForAll, refusedThisLaunch: refusedThisLaunch) == .ask else { return }
        ask(Question(serverID: nil, serverName: nil, automatic: true, open: {}))
    }

    /// The server is running: opens the tunnel, asks, or leaves it local.
    func serverRunning(_ id: UUID, name: String, open: @escaping () -> Void) {
        guard !closedByHand.contains(id) else { return }
        switch PermissionRules.whenRunning(state, once: allowedOnce(id), refusedThisLaunch: refusedThisLaunch) {
        case .go: untilStop.insert(id); open()
        case .ask: ask(Question(serverID: id, serverName: name, automatic: true, open: open))
        case .stay: break
        }
    }

    /// Someone pressed "Start tunnel".
    func pressed(_ id: UUID, name: String, open: @escaping () -> Void) {
        closedByHand.remove(id)
        switch PermissionRules.whenPressed(state, once: allowedOnce(id)) {
        case .go: open()
        case .ask: question = Question(serverID: id, serverName: name, automatic: false, open: open)
        case .stay: break
        }
    }

    /// Someone pressed "Stop tunnel".
    func stoppedByHand(_ id: UUID) {
        closedByHand.insert(id); once.remove(id); untilStop.remove(id)
        close(id)
    }

    /// The button can't do anything: refused twice, so only Settings can change it.
    func blocked(_ id: UUID) -> Bool { PermissionRules.whenPressed(state, once: allowedOnce(id)) == .stay }

    private func ask(_ q: Question) {
        guard question == nil else { return }
        if busy() { waiting = q } else { question = q }
    }

    /// The window that was in the way has closed.
    func windowClosed() {
        guard question == nil, !busy(), let q = waiting else { return }
        waiting = nil
        // The answer may have changed meanwhile, in Settings.
        if PermissionRules.whenRunning(state, once: q.serverID.map(allowedOnce) ?? onceForAll, refusedThisLaunch: refusedThisLaunch) == .ask { question = q }
    }

    // MARK: Answering

    func answer(_ reply: PermissionRules.Reply) {
        guard let q = question else { return }
        question = nil
        save(PermissionRules.after(reply, state))
        switch reply {
        case .allow:
            if q.automatic, let id = q.serverID { untilStop.insert(id) }
            q.open()
        case .once:
            if let id = q.serverID { once.insert(id); untilStop.insert(id) } else { onceForAll = true }
            q.open()
        case .deny: refusedThisLaunch = true
        }
    }

    /// The switch in Settings.
    func setAutomatic(_ on: Bool) { save(PermissionRules.afterSwitch(on, state)); onceForAll = false }

    /// "Ask me again" in Settings: as if nothing was ever answered.
    func forget() { save(.init()); refusedThisLaunch = false; onceForAll = false }

    /// There is an answer to forget.
    var hasAnswer: Bool { state.answer != nil || state.automatic != nil }

    private func save(_ new: PermissionRules.State) {
        state = new
        defaults.set(new.answer?.rawValue, forKey: Key.answer)
        defaults.set(new.refusals, forKey: Key.refusals)
        defaults.set(new.automatic, forKey: Key.automatic)
    }

    // MARK: Closing

    /// The server stopped, whatever page is open: "only this time" ends here, and a question about it no longer matters.
    func serverStopped(_ id: UUID) {
        closedByHand.remove(id); once.remove(id)
        // Someone who opens tunnels by hand and allowed it keeps the same address across a restart, as before.
        if untilStop.remove(id) != nil || state.automatic != false { close(id) }
        if question?.serverID == id, question?.automatic == true { question = nil }
        if waiting?.serverID == id { waiting = nil }
    }

    // MARK: Words

    /// One line in Settings that says where things stand.
    var status: String {
        if state.answer == .deny { return "You said no twice, so OMNIServers has stopped asking. Switch this on to allow it." }
        if state.opensByItself { return "You allowed this for all your Java servers." }
        if state.allowed { return "Off. “Start tunnel” in Network works without asking." }
        if state.automatic == false { return "Off. “Start tunnel” in Network asks first." }
        return "OMNIServers asks before the first one opens."
    }
}
