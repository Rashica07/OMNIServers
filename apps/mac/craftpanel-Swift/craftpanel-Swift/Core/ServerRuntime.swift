import Foundation

/// One line of console output. Mirrors `process::LogLine`.
struct LogLine: Identifiable, Sendable, Equatable {
    let id: UInt64
    /// "stdout" | "stderr" | "system"
    let stream: Stream
    let text: String

    enum Stream: String, Sendable {
        case stdout, stderr, system
    }
}

/// Everything the UI needs to know about a server's process, in one value.
/// Mirrors `process::ProcSnapshot`.
struct ProcSnapshot: Sendable, Equatable {
    var serverID: UUID
    var status: ServerStatus = .stopped
    var pid: Int32?
    var exitCode: Int32?
    var startedAt: Date?
    var stopRequested: Bool = false
    /// Server bailed because the EULA hasn't been accepted.
    var needsEULA: Bool = false
    /// Re-adopted from a session file after a OMNIServers restart — it's
    /// ours, not "external", but the console isn't captured.
    var reattached: Bool = false
}

/// Live state for one server's process. `@Observable` rather than a
/// hand-rolled event sink (`process.rs`'s `EventSink` trait exists because
/// Rust has to bridge to Tauri's event system and to tests) — SwiftUI
/// observes this directly, no event plumbing needed. That's the native win
/// here: the Rust side emits `server:log`/`server:status` events that the
/// frontend subscribes to; SwiftUI just reads the properties.
/// Not marked `@MainActor` at the class level — see `ProcessManager`'s
/// comment for why (a `@MainActor @Observable` class traps on dealloc on
/// this toolchain). Isolation is applied per-member instead.
@Observable
final class ServerRuntime {
    nonisolated let serverID: UUID

    @MainActor private(set) var snapshot: ProcSnapshot

    /// Every status change goes through here so side services (the Playit agent, the tunnel) hear about it exactly once,
    /// whichever path changed it (start, stop, crash, re-adopt).
    @MainActor private func setStatus(_ new: ServerStatus) {
        let old = snapshot.status
        snapshot.status = new
        if old != new {
            PlayitCoordinator.shared.statusChanged(serverID: serverID, status: new)
            if new == .stopped || new == .crashed { TunnelPermission.shared.serverStopped(serverID) }
        }
    }
    /// For tests and pictures only: looks like a server in this state. Nothing starts, and the tunnel code isn't told.
    @MainActor func pretend(_ status: ServerStatus, pid: Int32? = nil, startedAt: Date? = nil, needsEULA: Bool = false, reattached: Bool = false) {
        guard isRunningUnitTests else { return }
        snapshot.status = status; snapshot.pid = pid; snapshot.startedAt = startedAt
        snapshot.needsEULA = needsEULA; snapshot.reattached = reattached
    }
    /// What kind of server this runtime last launched (decides the stop command).
    @MainActor private var runningType: ServerType = .vanilla
    /// Bounded ring buffer, same 500-line cap as `process::RING_CAPACITY` —
    /// a server that's been up for days would otherwise pin unbounded
    /// memory holding console scrollback nobody reads.
    @MainActor private(set) var lines: [LogLine] = []

    static let ringCapacity = 500
    static let chatCapacity = 300

    /// The server's name, for notifications ("Steve joined · MCServ").
    @MainActor var displayName = "Server"
    /// Players online, from join/leave lines (seeded over RCON on re-adopt).
    @MainActor private(set) var online: [String] = []
    /// Chat, joins/leaves and advancements for the Chat tab.
    @MainActor private(set) var chat: [ChatEntry] = []
    @MainActor private var chatSeq: UInt64 = 0
    @MainActor private var logTailTask: Task<Void, Never>?
    /// Matches `process::GRACEFUL_STOP_SECS`.
    static let gracefulStopSeconds: UInt64 = 25
    /// OMNIHost writes the whole world on its way out: a big world on a slow disk needs longer.
    static let omniStopSeconds: UInt64 = 90
    static let omniSaveSeconds: TimeInterval = 120

    // MARK: OMNIHost state

    /// The running engine's own control channel, when it has one.
    @MainActor private var control: OmniHostControl.Endpoint?
    @MainActor private var serverDir: URL?
    /// The world as it was when a backup of a reattached server began: saving can't be switched off there.
    @MainActor private var worldBeforeBackup: [String: Date]?
    /// Backups running right now; saving goes back on when the last one is done.
    @MainActor private var pauseCount = 0
    /// Answered before, and now not for two minutes. The scheduler restarts it when the owner allows that.
    @MainActor private(set) var isHung = false
    /// Ended by us because it hung: that is a crash, not a stop.
    @MainActor private var endedAsHung = false
    @MainActor private var healthTask: Task<Void, Never>?
    /// The engine said the world couldn't be written (it carries on, and even exits as if all was well).
    @MainActor private var saveTrouble: String?
    @MainActor private var toldSaveTrouble = false
    @MainActor private var lastError: String?
    /// A stop was called off because the world couldn't be saved; the next one goes through.
    @MainActor private var stopWithoutSaving = false
    /// Why this server mustn't start right now (its world is being updated).
    @MainActor var maintenance: String?

    @MainActor private var stopSeconds: UInt64 { runningType.isOmniHost ? Self.omniStopSeconds : Self.gracefulStopSeconds }
    /// The longest a stop can take before it is forced, for whoever waits for it.
    @MainActor var stopBudget: TimeInterval {
        runningType.isOmniHost ? Self.omniSaveSeconds + TimeInterval(Self.omniStopSeconds) + 15 : TimeInterval(Self.gracefulStopSeconds) + 5
    }

    /// Console-only splash, printed by OMNIServers (not written to the
    /// server's own log). The Rust version linked the GitHub repo; left out
    /// here while that account is locked.
    static let banner = """
     ██████╗ ███╗   ███╗███╗   ██╗██╗
    ██╔═══██╗████╗ ████║████╗  ██║██║
    ██║   ██║██╔████╔██║██╔██╗ ██║██║
    ██║   ██║██║╚██╔╝██║██║╚██╗██║██║
    ╚██████╔╝██║ ╚═╝ ██║██║ ╚████║██║
     ╚═════╝ ╚═╝     ╚═╝╚═╝  ╚═══╝╚═╝
    ███████╗███████╗██████╗ ██╗   ██╗███████╗██████╗ ███████╗
    ██╔════╝██╔════╝██╔══██╗██║   ██║██╔════╝██╔══██╗██╔════╝
    ███████╗█████╗  ██████╔╝██║   ██║█████╗  ██████╔╝███████╗
    ╚════██║██╔══╝  ██╔══██╗╚██╗ ██╔╝██╔══╝  ██╔══██╗╚════██║
    ███████║███████╗██║  ██║ ╚████╔╝ ███████╗██║  ██║███████║
    ╚══════╝╚══════╝╚═╝  ╚═╝  ╚═══╝  ╚══════╝╚═╝  ╚═╝╚══════╝
          This server was set up with OMNIServers
    """

    @MainActor private var seq: UInt64 = 0
    @MainActor private var process: Process?
    @MainActor private var stdinPipe: Pipe?
    /// Cancelled on stop so a lingering reader task can't outlive the process.
    @MainActor private var readerTasks: [Task<Void, Never>] = []
    /// Set when this runtime was re-adopted after a restart — we only have
    /// the pid, not a live `Process` handle, so `stop`/`kill`/`writeStdin`
    /// all need a separate path. Mirrors `Runtime.adopted_pid`.
    @MainActor private var adoptedPid: Int32?
    /// `(port, password)` — lets a fresh app instance ask an adopted
    /// server to stop over RCON once Batch B's `RconClient` exists. Until
    /// then, adopted stop always falls back to signalling the pid
    /// directly (see `stop()`'s doc comment).
    @MainActor private var rcon: (port: UInt16, password: String)?
    /// Cancelled when the adopted server's exit is noticed, or when this
    /// runtime transitions to owning a real child via a fresh `start()`.
    @MainActor private var adoptedMonitorTask: Task<Void, Never>?

    @MainActor init(serverID: UUID) {
        self.serverID = serverID
        self.snapshot = ProcSnapshot(serverID: serverID)
    }

    nonisolated deinit {
        // Deliberately `nonisolated` and doing nothing: the last reference
        // to a runtime can be dropped from anywhere (XCTest's memory
        // checker, a detached task), and any isolated deinit — even an
        // empty one — routes teardown through
        // `swift_task_deinitOnExecutorImpl`, which aborts the process on
        // this toolchain. Verified against a real crash log, not guessed.
        // Reader tasks don't need cancelling here anyway: they hold a
        // `weak self`, and the pipes they read close when the child
        // process exits, which ends their `AsyncStream` naturally.
    }

    @MainActor var isRunning: Bool {
        switch snapshot.status {
        case .starting, .running, .stopping: true
        case .stopped, .crashed, .unknown: false
        }
    }

    // MARK: - Console

    @MainActor func push(_ stream: LogLine.Stream, _ text: String) {
        seq += 1
        lines.append(LogLine(id: seq, stream: stream, text: text))
        let capacity = AppDefaults.lightMode ? 200 : Self.ringCapacity
        if lines.count > capacity {
            lines.removeFirst(lines.count - capacity)
        }
        if stream != .system, let event = LiveEvent.parse(text) { apply(event) }
    }

    // MARK: - Players & chat

    @MainActor private func apply(_ event: LiveEvent) {
        switch event {
        case .join(let p):
            if !online.contains(p) { online.append(p) }
            appendChat(.join, who: p, text: "joined the game")
        case .leave(let p):
            online.removeAll { $0 == p }
            appendChat(.leave, who: p, text: "left the game")
        case .chat(let p, let text): appendChat(.chat, who: p, text: text)
        case .broadcast(let who, let text): appendChat(.broadcast, who: who, text: text)
        case .advancement(let p, let t): appendChat(.advancement, who: p, text: t)
        }
        PlayerNotifier.shared.setOnline(serverID, count: online.count)
        PlayerNotifier.shared.handle(event, serverID: serverID, serverName: displayName, onlineCount: online.count)
    }

    @MainActor func appendChat(_ kind: ChatEntry.Kind, who: String, text: String, date: Date = Date()) {
        chatSeq += 1
        chat.append(ChatEntry(id: chatSeq, date: date, kind: kind, who: who, text: text))
        if chat.count > Self.chatCapacity { chat.removeFirst(chat.count - Self.chatCapacity) }
    }

    /// Fills the Chat tab from `logs/latest.log` the first time it opens.
    @MainActor func loadChatHistory(serverDir: URL) async {
        guard chat.isEmpty else { return }
        let past = await Task.detached { ChatHistory.load(serverDir: serverDir) }.value
        guard chat.isEmpty else { return }
        for e in past { appendChat(e.kind, who: e.who, text: e.text, date: e.date) }
    }

    @MainActor private func clearOnline() {
        online = []
        PlayerNotifier.shared.setOnline(serverID, count: 0)
    }

    /// Sends chat as "<name> message" to everyone in-game (tellraw), and
    /// shows it in the Chat tab — tellraw isn't echoed to the console.
    @MainActor func sendChat(_ message: String, as name: String, record: ServerRecord) async throws {
        let json = ChatHistory.tellrawJSON(name: name, message: message)
        if adoptedPid != nil {
            _ = try await RconService.shared.run(record: record, command: "tellraw @a \(json)")
        } else {
            try writeStdin("tellraw @a \(json)")
        }
        appendChat(.mine, who: name, text: message)
    }

    /// Flush the world to disk and pause autosave, so a backup/snapshot
    /// taken now isn't a torn copy of region files mid-write. Waits for the
    /// server's own "Saved the game" (bounded). No-op when not running or
    /// reattached without stdin (returns false; caller should still proceed).
    /// OMNIHost answers whether the save worked: throws when it didn't, because a backup made then
    /// would look fine and miss what was built.
    @MainActor func pauseSaves(timeout: Duration = .seconds(10)) async throws -> Bool {
        if runningType.isOmniHost, isRunning { return try await pauseOmniSaves() }
        guard isRunning, adoptedPid == nil, snapshot.status == .running else { return false }
        let mark = seq
        do {
            try writeStdin("save-off")
            try writeStdin("save-all flush")
        } catch { return false }
        pauseCount += 1
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if lines.contains(where: { $0.id > mark && $0.text.contains("Saved the game") }) { break }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return true
    }

    /// The last backup to finish turns saving back on.
    @MainActor func resumeSaves() {
        pauseCount = max(0, pauseCount - 1)
        guard pauseCount == 0 else { return }
        try? writeStdin("save-on")
        if let before = worldBeforeBackup, let world = omniWorld, OmniHostGuard.fingerprint(world: world) != before {
            let why = "The server saved its world again while the backup was being made, so that backup may be incomplete. Stop the server and back up again to be sure."
            push(.system, "[alert] \(why)")
            if !isRunningUnitTests { Toasts.shared.error("Check the backup of \(displayName)", detail: why) }
        }
        worldBeforeBackup = nil
    }

    @MainActor private var omniWorld: URL? {
        serverDir.map { $0.appending(path: PumpkinConfig.levelName(serverDir: $0), directoryHint: .isDirectory) }
    }

    @MainActor private func pauseOmniSaves() async throws -> Bool {
        guard snapshot.status == .running else {
            throw ProcessError.notSaved("The server is still starting or stopping, so no backup was made. Try again when it's ready.")
        }
        if adoptedPid != nil, control == nil { return false }   // started by an older OMNIServers: nothing to ask
        pauseCount += 1
        do {
            if adoptedPid == nil, pauseCount == 1 { try writeStdin("save-off") }
            try await saveOmniWorld()
            if adoptedPid != nil, let world = omniWorld { worldBeforeBackup = OmniHostGuard.fingerprint(world: world) }
            return true
        } catch {
            resumeSaves()
            throw ProcessError.notSaved("The server couldn't save its world, so no backup was made. \(error.localizedDescription)")
        }
    }

    /// Returns once the world is on disk; throws with a plain reason when it isn't.
    @MainActor private func saveOmniWorld(timeout: TimeInterval = 180) async throws {
        saveTrouble = nil
        var answered = false
        if let control {
            do {
                try await OmniHostControl.save(control, timeout: timeout)
                answered = true
            } catch OmniHostControl.Failure.refused(let why) {
                throw ProcessError.notSaved(OmniHostLog.explain(why) ?? OmniHostLog.rename(why))
            } catch where adoptedPid != nil { throw error }   // no console to fall back on
            catch {}
        }
        if !answered {
            let mark = seq
            try writeStdin("save-all flush")
            let end = ContinuousClock.now + .seconds(60)
            while !lines.contains(where: { $0.id > mark && $0.text.contains("Saved the game") }) {
                guard isRunning, ContinuousClock.now < end else { throw OmniHostControl.Failure.noAnswer }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
        // Engine 0.2.2 says "saved" a moment early, and says yes even when it failed; its log tells.
        if let serverDir {
            let world = serverDir.appending(path: PumpkinConfig.levelName(serverDir: serverDir), directoryHint: .isDirectory)
            await Task.detached { await OmniHostGuard.waitUntilQuiet(world: world) }.value
        }
        if let saveTrouble { throw ProcessError.notSaved(saveTrouble) }
    }

    /// Before a stop: is everything written? False when it isn't and the stop was called off, so nobody loses
    /// what was just built. `final` (quitting) and a second Stop go ahead anyway.
    @MainActor private func saveBeforeStop(wasRunning: Bool, final: Bool) async -> Bool {
        guard wasRunning, let control else { return true }
        saveTrouble = nil
        var trouble: String?
        do { try await OmniHostControl.save(control, timeout: Self.omniSaveSeconds) }
        catch OmniHostControl.Failure.refused(let why) { trouble = OmniHostLog.explain(why) ?? OmniHostLog.rename(why) }
        catch {}   // no answer: the stop itself saves too
        try? await Task.sleep(for: .milliseconds(300))
        trouble = trouble ?? saveTrouble
        guard snapshot.status == .stopping else { return false }   // gone, or force-stopped, in the meantime
        guard let trouble, !final, !stopWithoutSaving else { return true }
        stopWithoutSaving = true
        snapshot.stopRequested = false
        setStatus(.running)
        push(.system, "Not stopped, because the world couldn't be saved. \(trouble) Then press Stop again. (Pressing Stop again now stops it anyway, and loses what isn't saved.)")
        if !isRunningUnitTests { Toasts.shared.error("\(displayName) wasn't stopped", detail: "The world couldn't be saved. \(trouble)") }
        return false
    }

    /// Watches the engine's own lines for what the console doesn't make clear.
    @MainActor private func notice(_ raw: String) {
        if OmniHostLog.isSaveTrouble(raw) {
            let why = OmniHostLog.explain(raw) ?? "The world couldn't be saved."
            saveTrouble = why
            if !toldSaveTrouble {
                toldSaveTrouble = true
                push(.system, "[alert] \(why)")
                if !isRunningUnitTests { Toasts.shared.error("\(displayName) can't save", detail: why) }
            }
        }
        if raw.contains("ERROR") || raw.contains("panicked at") {
            if OmniHostLog.explain(raw) != nil || lastError == nil { lastError = raw }
        }
    }

    /// Asks a running OMNIHost server every half minute whether it is still there. It only counts after a first
    /// answer, only when the game port is silent too, and not across a sleeping Mac or a backup. A server that
    /// answers but whose world stands still isn't caught by this.
    @MainActor private func spawnHealth(dir: URL) {
        healthTask?.cancel()
        isHung = false
        guard let control else { return }
        let port = PumpkinConfig.javaPort(serverDir: dir)
        healthTask = Task { [weak self] in
            var armed = false, misses = 0, toldSlow = false
            var last = Date(), lastSave = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard let self, !Task.isCancelled, self.isRunning else { return }
                let slept = Date().timeIntervalSince(last) > 90
                defer { last = Date() }
                if self.snapshot.status == .starting, !toldSlow, let s = self.snapshot.startedAt, Date().timeIntervalSince(s) > 300 {
                    toldSlow = true
                    self.push(.system, "Still starting. A large world that is being updated can take a while. Don't force-stop it.")
                }
                guard !slept, self.snapshot.status == .running, self.pauseCount == 0 else { misses = 0; continue }
                if await OmniHostControl.isAlive(control) {
                    if self.isHung { self.isHung = false; self.push(.system, "The server is answering again.") }
                    armed = true; misses = 0
                    // A reattached server may have been left with saving off by a backup that never finished.
                    if self.adoptedPid != nil, Date().timeIntervalSince(lastSave) > 300 {
                        lastSave = Date()
                        try? await OmniHostControl.save(control)
                    }
                    continue
                }
                guard armed else { continue }
                if let port, await OmniHostControl.answersPing(port: port) { misses = 0; continue }
                misses += 1
                if misses == 4, self.snapshot.status == .running {
                    self.isHung = true
                    self.push(.system, "[alert] The server hasn't answered for two minutes. It looks frozen.")
                }
            }
        }
    }

    /// Ends a frozen server so the scheduler can bring it back: asks first, forces after 20 seconds.
    @MainActor func endHung() {
        guard isHung, let pid = adoptedPid ?? process?.processIdentifier else { return }
        isHung = false
        endedAsHung = true
        push(.system, "Ending the frozen server…")
        ServerSession.terminate(pid: pid)
        Task {
            for _ in 0..<40 {
                try? await Task.sleep(for: .milliseconds(500))
                if !ServerSession.serverAlive(pid: pid) { return }
            }
            ServerSession.forceKill(pid: pid)
        }
    }

    /// Clears what belongs to one run, when it is over.
    @MainActor private func endOmniRun() {
        healthTask?.cancel()
        healthTask = nil
        control = nil
        pauseCount = 0
        worldBeforeBackup = nil
        isHung = false
        endedAsHung = false
        stopWithoutSaving = false
    }

    @MainActor func clearConsole() {
        lines.removeAll()
    }

    // MARK: - Adopt (Batch A-2)

    /// Re-adopt a server whose session file says it's still alive after a
    /// OMNIServers restart — Swift port of `ProcessManager::adopt`. We only
    /// ever have its pid, not a `Process` handle, so live console output
    /// isn't captured; Stop, force-kill, and (once Batch B lands) RCON
    /// still work.
    @MainActor func adopt(record: ServerRecord, session: ServerSession) {
        snapshot.pid = session.pid
        snapshot.startedAt = Date(timeIntervalSince1970: TimeInterval(session.startedAt))
        snapshot.exitCode = nil
        snapshot.stopRequested = false
        snapshot.needsEULA = false
        snapshot.reattached = true
        adoptedPid = session.pid
        if let port = session.rconPort, let password = session.rconPassword {
            rcon = (port, password)
        } else {
            rcon = nil
        }
        setStatus(.running)
        displayName = record.name
        runningType = record.serverType
        let dir = URL(fileURLWithPath: record.path)
        serverDir = dir
        control = record.serverType.isOmniHost ? PumpkinConfig.control(serverDir: dir) : nil
        toldSaveTrouble = false; lastError = nil
        push(.system, "Reattached to this server (pid \(session.pid)) after a OMNIServers restart. "
            + "Following its log file for new output; commands go over RCON.")
        spawnAdoptedMonitor(record: record, pid: session.pid)
        spawnLogTail(dir: dir)
        spawnHealth(dir: dir)
        if rcon != nil {
            Task { [weak self] in
                guard let list = try? await RconService.shared.players(record: record), let self else { return }
                self.online = list.players
                PlayerNotifier.shared.setOnline(self.serverID, count: list.players.count)
            }
        }
    }

    /// Polls the pid every 2s — the same shape as `spawn_adopted_monitor`,
    /// since a re-adopted process gives us nothing to `waitpid`/select on.
    @MainActor private func spawnAdoptedMonitor(record: ServerRecord, pid: Int32) {
        let dir = URL(fileURLWithPath: record.path)
        adoptedMonitorTask = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(2))
                if Task.isCancelled { return }
                if !ServerSession.serverAlive(pid: pid) {
                    guard let self else { return }
                    self.snapshot.pid = nil
                    // There is no exit code to read here, but OMNIHost's log ends with a clear line when it stopped by itself.
                    let crashed = self.runningType.isOmniHost && !self.snapshot.stopRequested
                        && (self.endedAsHung || !OmniHostGuard.endedCleanly(serverDir: dir))
                    self.push(.system, crashed ? "The server ended unexpectedly." : "Reattached server exited.")
                    self.adoptedPid = nil
                    self.endOmniRun()
                    self.setStatus(crashed ? .crashed : .stopped)
                    self.clearOnline()
                    self.logTailTask?.cancel()
                    ServerSession.clear(dir: dir)
                    return
                }
            }
        }
    }

    /// A re-adopted server has no stdout pipe: follow its latest.log so
    /// the console, chat and join notifications keep working.
    @MainActor private func spawnLogTail(dir: URL) {
        logTailTask?.cancel()
        logTailTask = Task { [weak self] in
            var tail = LogTailer(serverDir: dir)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                let new = tail.poll()
                guard let self, self.adoptedPid != nil else { return }
                for line in new {
                    guard self.runningType.isOmniHost else { self.push(.stdout, line); continue }
                    self.notice(line)
                    if let shown = OmniHostLog.simplify(line) { self.push(.stdout, shown) }
                }
            }
        }
    }

    // MARK: - Lifecycle

    /// `force` overrides another device's live lease on a folder-shared
    /// server — the caller (Settings' Share card) offers this as an
    /// explicit "Start Anyway" retry after the lease conflict error below.
    @MainActor func start(record: ServerRecord, adapter: MinecraftAdapter = MinecraftAdapter(), force: Bool = false) throws {
        guard !isRunning else {
            throw ProcessError.alreadyRunning
        }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: record.path, isDirectory: &isDir), isDir.boolValue else {
            throw ProcessError.folderMissing(record.path)
        }
        if let maintenance { throw ProcessError.launchFailed(maintenance) }
        // Starting again lets RCON back in (a stop had closed it so the server could exit).
        let sid = serverID
        Task { await RconService.shared.endShutdown(sid) }

        // Folder-shared server: take the advisory lease before we touch
        // the world. Throws "In use on X" if someone else holds it live
        // and `force` wasn't passed — matches `start_inner`'s own
        // claim-before-launch ordering exactly.
        let shareDir = URL(fileURLWithPath: record.path)
        let shared = ShareLease.readShare(dir: shareDir) != nil
        if shared { try ShareLease.claim(dir: shareDir, deviceID: ShareLease.thisDeviceID, force: force) }
        do { try launch(record: record, adapter: adapter, shareDir: shareDir) } catch {
            // It never ran, so another device may have it.
            if shared { ShareLease.release(dir: shareDir, deviceID: ShareLease.thisDeviceID) }
            throw error
        }
    }

    @MainActor private func launch(record: ServerRecord, adapter: MinecraftAdapter, shareDir: URL) throws {

        // Server still on the generic `java` (Apple's stub when no JDK is
        // registered)? Point it at a matching installed runtime first.
        if record.serverType.usesJava, let resolved = JavaProbe.autoResolve(javaPath: record.javaPath, mcVersion: record.mcVersion) {
            record.javaPath = resolved
            push(.system, "Using Java at \(resolved)")
        }

        let config = ServerConfig(
            path: URL(fileURLWithPath: record.path),
            launchTarget: record.launchTarget,
            javaPath: record.javaPath,
            ramMB: record.ramMB,
            serverType: record.serverType,
            jvmArgs: CrossplayManager.launchJvmArgs(serverDir: URL(fileURLWithPath: record.path), serverType: record.serverType, userArgs: record.jvmArgs)
        )
        // Forge/NeoForge servers launched via an args file read JVM flags
        // from `user_jvm_args.txt`, not argv — has to be written before
        // `startCommand` builds the `@user_jvm_args.txt` command line.
        MinecraftAdapter.ensureUserJVMArgs(config: config)
        runningType = record.serverType
        if record.serverType.isGame {
            guard GameServers.isPlatformSupported(record.serverType) else {
                throw ProcessError.launchFailed("\(record.serverType.label) has no server for macOS. Use a Windows or Linux PC.")
            }
            guard FileManager.default.fileExists(atPath: config.path.appending(path: record.launchTarget).path) else {
                throw ProcessError.launchFailed("The server program (\(record.launchTarget)) is missing from \(record.path).")
            }
            _ = GameServers.fix(type: record.serverType, dir: config.path, name: record.name)
        }
        let omniProc: Process? = record.serverType.isOmniHost ? OmniHostAdapter.startCommand(config: config) : nil
        if record.serverType.isOmniHost {
            guard omniProc != nil else {
                throw ProcessError.launchFailed(OmniHostAdapter.missingEngineReason(launchTarget: record.launchTarget, serverDir: config.path))
            }
            let tag = OmniHostAdapter.engineTag(launchTarget: record.launchTarget, serverDir: config.path)
            for note in try OmniHostAdapter.prepareFolder(config.path, engineTag: tag) { push(.system, "[alert] \(note)") }
        }
        let proc = omniProc ?? (record.serverType.isGame ? GameServers.startCommand(config: config) : adapter.startCommand(config: config))

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        let stdinPipe = Pipe()
        proc.standardOutput = stdoutPipe
        proc.standardError = stderrPipe
        proc.standardInput = stdinPipe
        if record.serverType.isOmniHost { push(.system, "Starting OMNIHost…") }

        // Fresh run: reset transient state, keep the ring so the previous
        // session stays visible until the first new line arrives — same
        // reasoning as `start_inner`'s comment on the Rust side.
        snapshot.exitCode = nil
        snapshot.stopRequested = false
        snapshot.needsEULA = false
        snapshot.reattached = false
        displayName = record.name
        clearOnline()

        do {
            try proc.run()
        } catch {
            throw ProcessError.launchFailed(
                !record.serverType.usesJava
                    ? "Failed to launch the server: \(error.localizedDescription)"
                    : "Failed to launch java (\(record.javaPath)): \(error.localizedDescription)"
            )
        }

        self.process = proc
        self.stdinPipe = stdinPipe
        // Real bug, found live on the Rust side and ported here as a
        // deliberate fix, not an afterthought: if this server was ever
        // reattached (`adopt()`) before — even a launch or two ago —
        // `adoptedPid` would stick around in this same runtime forever if
        // nothing ever cleared it. `stop()`/`forceKill()` check
        // `adoptedPid` first, so a later stop would keep targeting that
        // old, long-dead pid instead of the real child this exact call
        // just spawned — the real process would never get a correct kill
        // signal, and if the OS ever recycled that old pid onto some
        // unrelated process, a naive alive-check could even look like it
        // was still "gracefully" waiting on it. From here on this runtime
        // genuinely owns a fresh child process — that's the only truth
        // `stop`/`kill` should use.
        adoptedMonitorTask?.cancel()
        logTailTask?.cancel()
        adoptedMonitorTask = nil
        adoptedPid = nil
        rcon = nil
        endOmniRun()
        serverDir = shareDir
        control = record.serverType.isOmniHost ? PumpkinConfig.control(serverDir: shareDir) : nil
        saveTrouble = nil; toldSaveTrouble = false; lastError = nil

        snapshot.pid = proc.processIdentifier
        snapshot.startedAt = .now
        setStatus(.starting)
        push(.system, record.serverType.isGame ? GameServers.banner(game: record.serverType.label) : Self.banner) // "made with OMNIServers" splash (watermark.rs)
        push(.system, "Launched pid \(proc.processIdentifier): \(([proc.executableURL?.path ?? record.javaPath] + (proc.arguments ?? [])).joined(separator: " "))")

        readerTasks = [
            spawnReader(stdoutPipe, stream: .stdout, serverType: record.serverType, adapter: adapter),
            spawnReader(stderrPipe, stream: .stderr, serverType: record.serverType, adapter: adapter),
            spawnShareHeartbeat(dir: shareDir),
        ]
        let dir = URL(fileURLWithPath: record.path)
        spawnMonitor(proc, dir: dir)
        spawnHealth(dir: dir)

        // Record the session so a OMNIServers restart re-adopts this
        // server instead of calling it "external".
        let (rconPort, rconPassword) = RconEndpointReader.read(dir: dir)
        ServerSession.write(dir: dir, session: ServerSession(
            pid: proc.processIdentifier,
            launcherPid: ProcessInfo.processInfo.processIdentifier,
            startedAt: Int64(Date().timeIntervalSince1970),
            rconPort: rconPort,
            rconPassword: rconPassword
        ))
    }

    /// Graceful: send `stop` over stdin, then force-kill after a timeout.
    /// Mirrors `ProcessManager::stop`. An adopted server has no stdin pipe
    /// to write to, so it takes a separate path via `adoptedPid`.
    /// OMNIHost saves first and says so when it can't (see `saveBeforeStop`); the clock starts after that.
    @MainActor func stop(final: Bool = false) throws {
        guard isRunning else {
            throw ProcessError.notRunning
        }
        let wasRunning = snapshot.status == .running
        if let pid = adoptedPid {
            try stopAdopted(pid: pid, wasRunning: wasRunning, final: final)
            return
        }
        guard let proc = process else {
            throw ProcessError.notRunning
        }
        snapshot.stopRequested = true
        setStatus(.stopping)
        push(.system, runningType.isOmniHost ? "Saving the world, then stopping…" : "Stop requested — sending 'stop'…")
        // Hang up our RCON connection first: the server waits for it to close before it will exit.
        let id = serverID
        Task { [weak self] in
            await RconService.shared.beginShutdown(id)
            guard let self else { return }
            if self.runningType.isOmniHost, await self.saveBeforeStop(wasRunning: wasRunning, final: final) == false { return }
            try? self.writeStdin(GameServers.stopCommand(self.runningType))
            self.watchStop(proc)
        }
    }

    @MainActor private func watchStop(_ proc: Process) {
        let seconds = stopSeconds, omni = runningType.isOmniHost
        // Watchdog: kill if it hasn't exited in time. Never trails off
        // silently — confirms the kill actually landed and says so either
        // way, the same hardening the Rust side got after a real
        // stuck-in-"Stopping" report.
        Task { [weak self] in
            for _ in 0..<(seconds * 2) {
                try? await Task.sleep(for: .milliseconds(500))
                if !proc.isRunning { return }
            }
            guard let self else { return }
            self.push(.system, "Graceful stop timed out — killing process.")
            if omni { ServerSession.terminate(pid: proc.processIdentifier) } else { proc.terminate() }
            for _ in 0..<(omni ? 20 : 2) where proc.isRunning { try? await Task.sleep(for: .milliseconds(omni ? 500 : 400)) }
            if proc.isRunning {
                // SIGTERM didn't take — escalate to SIGKILL, which a
                // JVM wedged in shutdown can't ignore.
                kill(proc.processIdentifier, SIGKILL)
                // A big Java process can take several seconds to disappear; only report a problem if it really won't go.
                for _ in 0..<20 where proc.isRunning { try? await Task.sleep(for: .milliseconds(500)) }
                if proc.isRunning {
                    self.push(.system, "pid \(proc.processIdentifier) is still around after a force-kill — it may need a manual kill.")
                }
            }
        }
    }

    /// Stop path for a re-adopted server — we only have its pid, no
    /// `Process` handle and no stdin pipe. Mirrors `ProcessManager::stop`'s
    /// adopted branch: try RCON `stop` first, and only fall back to
    /// signalling the pid directly if the RCON connection fails (no
    /// recorded endpoint, wrong password, server unreachable, etc).
    @MainActor private func stopAdopted(pid: Int32, wasRunning: Bool, final: Bool) throws {
        snapshot.stopRequested = true
        setStatus(.stopping)

        if runningType.isOmniHost {
            push(.system, "Saving the world, then stopping…")
            Task { [weak self] in
                guard let self, await self.saveBeforeStop(wasRunning: wasRunning, final: final) else { return }
                ServerSession.terminate(pid: pid)   // Ctrl-C: the engine saves once more and leaves
                self.watchAdoptedStop(pid: pid)
            }
            return
        }
        if let (port, password) = rcon {
            push(.system, "Stop requested — 'stop' over RCON…")
            let id = serverID
            Task { [weak self] in
                await RconService.shared.beginShutdown(id)      // close the pooled connection; "stop" goes over a fresh one
                do {
                    let client = try await RconClient.connect(host: "127.0.0.1", port: port, password: password)
                    _ = try? await client.command("save-all")
                    _ = try? await client.command("stop")
                    await client.disconnect()
                } catch {
                    // RCON didn't take -- fall back to signalling the pid,
                    // same as Rust's `sent_rcon = false` path.
                    self?.push(.system, "Stop requested — terminating the process…")
                    ServerSession.terminate(pid: pid)
                }
            }
        } else {
            push(.system, "Stop requested — terminating the process…")
            ServerSession.terminate(pid: pid)
        }

        watchAdoptedStop(pid: pid)
    }

    @MainActor private func watchAdoptedStop(pid: Int32) {
        let seconds = stopSeconds
        // The adopted-monitor task (running since `adopt()`) is what
        // notices the exit and settles status — this watchdog only kills
        // and reports, exactly like the owned-child path.
        Task { [weak self] in
            for _ in 0..<(seconds * 2) {
                try? await Task.sleep(for: .milliseconds(500))
                if !ServerSession.serverAlive(pid: pid) { return }
            }
            guard let self else { return }
            self.push(.system, "Graceful stop timed out — killing process.")
            ServerSession.forceKill(pid: pid)
            for _ in 0..<20 where ServerSession.serverAlive(pid: pid) { try? await Task.sleep(for: .milliseconds(500)) }
            if ServerSession.serverAlive(pid: pid) {
                self.push(.system, "pid \(pid) is still around after a force-kill — it may need a manual kill.")
            }
        }
    }

    /// Force kill now. Mirrors `ProcessManager::kill`.
    @MainActor func forceKill() throws {
        if let pid = adoptedPid {
            snapshot.stopRequested = true
            push(.system, "Force killing process.")
            ServerSession.forceKill(pid: pid)
            return
        }
        guard let proc = process, proc.isRunning else {
            throw ProcessError.notRunning
        }
        snapshot.stopRequested = true
        push(.system, "Force killing process.")
        kill(proc.processIdentifier, SIGKILL)
    }

    @MainActor func writeStdin(_ line: String) throws {
        if adoptedPid != nil {
            throw ProcessError.adopted
        }
        guard let stdinPipe, isRunning else {
            throw ProcessError.notRunning
        }
        guard let data = (line + "\n").data(using: .utf8) else { return }
        // Throwing API: with SIGPIPE ignored (AppDelegate), a server that
        // died between the isRunning check and here yields EPIPE as a Swift
        // error. The old `write(_:)` raised an uncatchable ObjC exception.
        do {
            try stdinPipe.fileHandleForWriting.write(contentsOf: data)
        } catch {
            throw ProcessError.notRunning
        }
    }

    /// Somebody pressed Accept in the console: the next start goes through.
    @MainActor func acceptEULA(record: ServerRecord) throws {
        try Eula.write(in: URL(fileURLWithPath: record.path))
        snapshot.needsEULA = false
    }

    // MARK: - Private

    /// Refreshes the folder-share lease every 30s while running — a no-op
    /// when this server isn't shared (`heartbeat` checks that itself).
    /// Release happens once, from `spawnMonitor`'s own exit detection, so
    /// this task only needs cancelling, not its own release call — same
    /// shape as `spawn_share_keeper`'s try_wait loop.
    @MainActor private func spawnShareHeartbeat(dir: URL) -> Task<Void, Never> {
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                if Task.isCancelled { return }
                ShareLease.heartbeat(dir: dir, deviceID: ShareLease.thisDeviceID)
            }
        }
    }

    /// Reads a pipe line-by-line off the main actor, hopping back only to
    /// append. `AsyncStream` over `readabilityHandler` rather than a
    /// blocking read loop on a thread — the structured-concurrency
    /// equivalent of `process.rs`'s `spawn_reader` thread.
    @MainActor private func spawnReader(
        _ pipe: Pipe,
        stream: LogLine.Stream,
        serverType: ServerType,
        adapter: MinecraftAdapter
    ) -> Task<Void, Never> {
        let lines = Self.lineStream(from: pipe)
        return Task { [weak self] in
            for await text in lines {
                guard let self else { return }
                if text.contains("You need to agree to the EULA") {
                    self.snapshot.needsEULA = true
                }
                // promote Starting -> Running once the server reports ready
                if self.snapshot.status == .starting {
                    let running = serverType == .omnihost
                        ? OmniHostAdapter.parseStatus(text) == .running
                        : serverType.isGame
                        ? GameServers.parseStatus(serverType, output: text) == .running
                        : serverType.isBedrock
                        ? BedrockAdapter.parseStatus(text) == .running
                        : adapter.parseStatus(output: text) == .running
                    if running {
                        self.setStatus(.running)
                    }
                }
                if serverType == .omnihost {
                    self.notice(text)
                    // Short lines under the OMNIHost name; engine chatter is dropped.
                    if let shown = OmniHostLog.simplify(text) { self.push(stream, shown) }
                    continue
                }
                self.push(stream, text)
            }
        }
    }

    /// Splits raw pipe bytes into whole lines. Buffers a partial trailing
    /// line across reads — a naive per-chunk split would tear log lines in
    /// half at arbitrary byte boundaries, which is exactly the kind of bug
    /// that only shows up under real load.
    private nonisolated static func lineStream(from pipe: Pipe) -> AsyncStream<String> {
        AsyncStream { continuation in
            let buffer = LineBuffer()
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty {
                    handle.readabilityHandler = nil
                    if let tail = buffer.flush() { continuation.yield(tail) }
                    continuation.finish()
                    return
                }
                for line in buffer.append(data) {
                    continuation.yield(line)
                }
            }
            continuation.onTermination = { _ in
                pipe.fileHandleForReading.readabilityHandler = nil
            }
        }
    }

    /// Polls for exit and settles the final status. Mirrors
    /// `process.rs`'s `spawn_monitor`, including the
    /// "requested-or-clean-exit means Stopped, otherwise Crashed" rule.
    @MainActor private func spawnMonitor(_ proc: Process, dir: URL) {
        Task { [weak self] in
            while proc.isRunning {
                try? await Task.sleep(for: .milliseconds(400))
            }
            guard let self else { return }
            let code = proc.terminationStatus
            self.snapshot.exitCode = code
            self.snapshot.pid = nil

            let clean = code == 0
            let final: ServerStatus = !self.endedAsHung && (self.snapshot.stopRequested || clean) ? .stopped : .crashed
            let how = proc.terminationReason == .uncaughtSignal
                ? "terminated by signal"
                : "exit code \(code)"
            self.push(.system, "Process ended (\(how)) — \(final == .crashed ? "crash" : "stopped")")
            if self.runningType.isOmniHost {
                // Its last lines may still be on their way through the pipe.
                try? await Task.sleep(for: .milliseconds(200))
                if final == .crashed, let why = self.lastError.flatMap(OmniHostLog.explain) { self.push(.system, "Why: \(why)") }
                if final == .stopped, let trouble = self.saveTrouble { self.push(.system, "[alert] It stopped without saving everything. \(trouble)") }
            }
            self.endOmniRun()
            self.setStatus(final)
            self.clearOnline()
            ShareLease.release(dir: dir, deviceID: ShareLease.thisDeviceID)
            self.readerTasks.forEach { $0.cancel() }
            self.readerTasks = []
            self.process = nil
            self.stdinPipe = nil
            ServerSession.clear(dir: dir)
        }
    }
}

/// Thread-safe accumulator for partial lines across pipe reads.
/// `readabilityHandler` fires on an arbitrary queue, so this needs its own
/// lock rather than relying on actor isolation — and must be explicitly
/// `nonisolated`, since this file's default isolation is MainActor and
/// inheriting that here would be a lie (the compiler correctly flagged it).
nonisolated final class LineBuffer: @unchecked Sendable {
    private var pending = Data()
    private let lock = NSLock()

    func append(_ data: Data) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        pending.append(data)
        var out: [String] = []
        while let idx = pending.firstIndex(of: UInt8(ascii: "\n")) {
            let lineData = pending[pending.startIndex..<idx]
            pending.removeSubrange(pending.startIndex...idx)
            let text = String(decoding: lineData, as: UTF8.self)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            out.append(text)
        }
        // A stream that never sends '\n' must not grow memory forever.
        if pending.count > Self.maxLine {
            out.append(String(decoding: pending, as: UTF8.self))
            pending.removeAll(keepingCapacity: false)
        }
        return out
    }

    static let maxLine = 64 * 1024

    func flush() -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard !pending.isEmpty else { return nil }
        let text = String(decoding: pending, as: UTF8.self)
        pending.removeAll()
        return text.isEmpty ? nil : text
    }
}

enum ProcessError: LocalizedError {
    case alreadyRunning
    case notRunning
    case folderMissing(String)
    case launchFailed(String)
    /// Tried to write to stdin on a re-adopted server, which has none.
    case adopted
    /// The world couldn't be written, said in plain words.
    case notSaved(String)

    var errorDescription: String? {
        switch self {
        case .alreadyRunning: "Server is already running."
        case .notRunning: "Server is not running."
        case .folderMissing(let p): "Server folder is missing: \(p)"
        case .launchFailed(let m), .notSaved(let m): m
        case .adopted: "This server was reattached after a restart — send commands from the Players tab (RCON)."
        }
    }
}
