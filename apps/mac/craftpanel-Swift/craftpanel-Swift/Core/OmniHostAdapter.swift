import Foundation

struct OmniHostDetection: Codable, Sendable {
    var launchTarget: String
    var mcVersion: String
}

/// OMNIHost servers run on PumpkinMC (see `PumpkinEngine`): one native binary, no Java.
nonisolated enum OmniHostAdapter {
    /// Folder is an OMNIHost server when it has Pumpkin's `pumpkin.toml` (or the older `omnihost.toml`).
    /// It gets the engine its world belongs to, which isn't always the newest one.
    static func inspect(at path: URL, root: URL = PumpkinEngine.root) -> OmniHostDetection? {
        let fm = FileManager.default
        for name in [PumpkinConfig.fileName, "omnihost.toml"] where fm.fileExists(atPath: path.appending(path: name).path) {
            let r = OmniHostGuard.engine(forFolder: path)
            return OmniHostDetection(launchTarget: PumpkinEngine.binaryURL(tag: r.tag, root: root).path, mcVersion: r.minecraft)
        }
        return nil
    }

    /// The release a server runs, nil for a program of its own.
    static func engineTag(launchTarget: String, serverDir: URL) -> String? {
        if let t = PumpkinEngine.tag(ofBinary: launchTarget) { return t }
        // Older versions of OMNIServers stored a bare "pumpkin" when no engine was installed yet.
        if launchTarget.hasPrefix("/") || FileManager.default.isExecutableFile(atPath: serverDir.appending(path: launchTarget).path) { return nil }
        return OmniHostGuard.engine(forFolder: serverDir).tag
    }

    /// The program to run: the path stored with the server, else a file of that name in the server
    /// folder, else this same release from this Mac's engine folder. nil when there is none. Never
    /// another release: that would change the world.
    static func resolveBinary(launchTarget: String, serverDir: URL, root: URL = PumpkinEngine.root) -> URL? {
        let fm = FileManager.default
        if launchTarget.hasPrefix("/"), fm.isExecutableFile(atPath: launchTarget) {
            return URL(fileURLWithPath: launchTarget)
        }
        let local = serverDir.appending(path: launchTarget)
        if !launchTarget.isEmpty, !launchTarget.hasPrefix("/"), fm.isExecutableFile(atPath: local.path) { return local }
        return engineTag(launchTarget: launchTarget, serverDir: serverDir).flatMap { PumpkinEngine.installedBinary(tag: $0, root: root) }
    }

    /// Shown when a server's engine file is gone.
    static func missingEngineReason(launchTarget: String, serverDir: URL) -> String {
        guard let tag = engineTag(launchTarget: launchTarget, serverDir: serverDir), PumpkinEngine.release(tag: tag) != nil else {
            return "This server's engine program is missing: \(launchTarget)"
        }
        return "The OMNIHost engine for Minecraft \(PumpkinEngine.minecraft(ofTag: tag)) isn't on this Mac. Open this server's Settings and choose Download engine."
    }

    /// Pumpkin keeps its config, world, plugins and logs in the working folder, so run it there.
    /// It reads commands (`stop`) from stdin when it isn't attached to a terminal.
    static func startCommand(config: ServerConfig, root: URL = PumpkinEngine.root) -> Process? {
        guard let exe = resolveBinary(launchTarget: config.launchTarget, serverDir: config.path, root: root) else { return nil }
        let p = Process()
        p.executableURL = exe
        p.currentDirectoryURL = config.path
        p.arguments = []
        return p
    }

    /// From Pumpkin's own log lines (checked against the real binary, 0.2.2+26.3-26.60).
    static func parseStatus(_ text: String) -> ServerStatus {
        let o = text.lowercased()
        if o.contains("server is now running") { return .running }
        if o.contains("received interrupt signal") || o.contains("stopped accepting incoming connections")
            || o.contains("stop requested") { return .stopping }
        if o.contains("panicked at") || o.contains("thread 'main' panicked") { return .crashed }
        return .unknown
    }

    /// Everything a server folder needs before a start: a world that is safe to open, the settings
    /// OMNIServers relies on, and the icon (never replacing one the user chose).
    /// Returns lines for the console; throws, changing nothing risky, when it shouldn't start.
    @MainActor static func prepareFolder(_ dir: URL, engineTag: String?) throws -> [String] {
        let notes = try OmniHostGuard.check(serverDir: dir, engineTag: engineTag)
        try PumpkinConfig.prepare(serverDir: dir, controlPort: OmniHostControl.freePort())
        BrandingManager.installOmniHostIcon(serverDir: dir)
        if let engineTag {
            OmniHostGuard.stamp(world: dir.appending(path: PumpkinConfig.levelName(serverDir: dir), directoryHint: .isDirectory), tag: engineTag)
        }
        return notes
    }
}

/// Turns the engine's console output into short lines under the OMNIHost name:
/// `[12:00:00] Ready on port 25565`. Start-up chatter, banners and engine internals are dropped;
/// player, chat, warning and error lines are kept.
nonisolated enum OmniHostLog {
    private static let ansi = "\u{1B}\\[[0-9;]*m"
    private static let noise = [
        "donat", "discord", "report issues", "heavy development", "embedded test instance",
        "embedded context provider", "enabled dimensions", "loading minecraft:", "nethernet",
        "stopped accepting incoming", "ending player tasks", "plugins unloaded", "starting save",
        "starting worlds", "saving level", "saving chunks", "joining 1 threads", "schedule: waiting",
        "flushing", "completed worlds", "telemetry", "not a tty",
        "function(s)", "environment(s)", "joining 0 threads", "management server is listening",
        "changed because values were missing", "missing values were filled", "found existing log file", "a new version of pumpkin",
    ]

    /// Every spelling of the engine's name becomes OMNIHost.
    static func rename(_ s: String) -> String {
        s.replacingOccurrences(of: "pumpkin(mc)?", with: "OMNIHost", options: [.regularExpression, .caseInsensitive])
    }

    /// nil means "don't show this line".
    static func simplify(_ raw: String) -> String? {
        let clean = raw.replacingOccurrences(of: ansi, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if clean.isEmpty { return nil }
        // The engine's log file has no times: `[INFO] message`.
        if let m = clean.range(of: #"^\[(TRACE|DEBUG|INFO|WARN|ERROR)\] "#, options: .regularExpression) {
            let level = clean[m].dropFirst().prefix { $0 != "]" }
            let now = Date().formatted(.verbatim("\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
                                                 locale: Locale(identifier: "en_GB"), timeZone: .current, calendar: .current))
            return simplify("\(now) \(level) \(clean[m.upperBound...])")
        }
        let pattern = #"^(\d{2}:\d{2}:\d{2})\s+(TRACE|DEBUG|INFO|WARN|ERROR)\s+(.*)$"#
        guard let m = clean.range(of: pattern, options: .regularExpression) else {
            return noise.contains(where: { clean.lowercased().contains($0) }) ? nil : rename(clean)
        }
        let parts = clean[m].split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2 else { return rename(clean) }
        let time = String(parts[0])
        let rest = parts[1].drop { $0 == " " }
        let level = rest.prefix { $0 != " " }
        let msg = rest.dropFirst(level.count).drop { $0 == " " }
        if level == "TRACE" || level == "DEBUG" { return nil }
        let lower = msg.lowercased()
        if !msg.hasPrefix("<"), noise.contains(where: { lower.contains($0) }) { return nil }   // never hide what a player says

        let text: String
        if lower.hasPrefix("starting pumpkin") {
            let tag = msg.split(separator: " ").first { $0.contains("+") }.map(String.init)
            text = "Starting OMNIHost" + (tag.map { " (Minecraft \(PumpkinEngine.minecraft(ofTag: $0)))" } ?? "")
        } else if lower.contains("all worlds loaded") {
            text = "World loaded"
        } else if lower.contains("server is now running") {
            if let r = msg.range(of: #"Java Edition: [^\s|]*:(\d+)"#, options: .regularExpression),
               let port = msg[r].split(separator: ":").last {
                text = "Ready. Join on port \(port)"
            } else { text = "Ready" }
        } else if lower.contains("creating a new world") {
            text = "Creating a new world"
        } else if lower.contains("received interrupt signal") {
            text = "Stopping…"
        } else if lower.contains("the server has stopped") {
            text = "Stopped"
        } else if lower.contains("completed save") {
            text = "World saved"
        } else {
            text = rename(String(msg))
        }
        switch level {
        case "WARN": return "[\(time)] Warning: \(text)"
        case "ERROR": return "[\(time)] Error: \(text)"
        default: return "[\(time)] \(text)"
        }
    }

    // MARK: In plain words

    /// The disk is full, or the world couldn't be written.
    static func isSaveTrouble(_ raw: String) -> Bool {
        let l = raw.lowercased()
        return l.contains("no space left") || l.contains("not enough space") || l.contains("failed to save") || l.contains("error saving")
    }

    /// What an engine error means for the person running the server. nil when we don't know it.
    static func explain(_ raw: String) -> String? {
        let l = raw.lowercased()
        if l.contains("no space left") || l.contains("not enough space") { return "Your disk is full, so the world can't be saved. Free up some space." }
        if l.contains("address already in use") || l.contains("failed to bind") {
            return "Another program is already using this server's port. Stop the other server, or give this one another port."
        }
        if l.contains("chunk dataversion") {
            return "Parts of this world were last saved by a Minecraft version OMNIHost can't read. In Minecraft, use Optimize World on it, then try again."
        }
        if l.contains("dataversion") || l.contains("data version") { return "This world is from a Minecraft version this engine can't open." }
        if l.contains("level.dat") || l.contains("world info") || l.contains("deserialization error") {
            return "This world's main file can't be read. Restore the latest backup."
        }
        if l.contains("permission denied") || l.contains("read-only file system") { return "The server isn't allowed to write in its folder. Check the folder's permissions." }
        if l.contains(".toml"), l.contains("pars") || l.contains("invalid") || l.contains("expected") {
            return "There is a mistake in this server's settings file (\(PumpkinConfig.fileName)). Undo your last change to it, or restore a backup."
        }
        if l.contains("out of memory") || l.contains("memory allocation") { return "Your computer ran out of memory." }
        if l.contains("panicked at") { return "Something failed inside the engine." }
        if l.contains("failed to save") || l.contains("error saving") { return "The world couldn't be saved." }
        return nil
    }

    /// The first thing that went wrong in a finished run's output.
    static func firstError(in output: String) -> String? {
        let lines = output.components(separatedBy: .newlines).map { $0.replacingOccurrences(of: ansi, with: "", options: .regularExpression) }
        if let e = lines.lazy.compactMap(explain).first { return e }
        return lines.first { $0.contains("ERROR") }.map { rename($0.components(separatedBy: "ERROR").last!.trimmingCharacters(in: .whitespaces)) }
    }
}
