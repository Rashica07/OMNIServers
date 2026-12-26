import Foundation
import CryptoKit

/// The engine behind OMNIHost: PumpkinMC, a native Rust Minecraft server (GPLv3).
///
/// OMNIServers does not bundle it. It downloads a release from the list below from Pumpkin's GitHub
/// releases, checks the SHA-256 in that release's `checksums.sha256`, and keeps it under
/// `Application Support/CraftPanel/engines/pumpkin/<tag>/pumpkin`. A server records the
/// absolute path of the binary it was made with, so a later engine update never changes an
/// existing server by surprise: moving to a newer one is `OmniHostUpdate`, which backs the world up first.
nonisolated enum PumpkinEngine {
    /// One engine release OMNIServers knows how to run.
    struct Release: Sendable, Equatable {
        /// The release's tag on GitHub, `<engine>+<Minecraft>-<Bedrock>`.
        var tag: String
        /// The world save versions it can open. The upper end is what it writes.
        var worldVersions: ClosedRange<Int>
        /// The Minecraft version of the oldest world it can take over, for messages.
        var oldestWorld: String
        var minecraft: String { PumpkinEngine.minecraft(ofTag: tag) }
    }

    /// Newest first. **A new Minecraft version is one new line at the top** (and the same line in
    /// `PumpkinEngine.cs`): new servers use the first line, existing ones offer to update to it.
    /// Never delete an old line: worlds made with that engine need it to move forward.
    static let releases: [Release] = [
        Release(tag: "0.3.1+26.4.1-26.70", worldVersions: 4671...5141, oldestWorld: "1.21.11"),
        Release(tag: "0.2.2+26.3-26.60", worldVersions: 4435...5023, oldestWorld: "1.21.6"),
    ]
    static var current: Release { releases[0] }
    static var pinnedTag: String { current.tag }
    /// The Java Minecraft version new servers speak.
    static var minecraftVersion: String { current.minecraft }

    static func release(tag: String) -> Release? { releases.first { $0.tag == tag } }

    /// `0.3.1+26.4.1-26.70` -> `26.4.1`.
    static func minecraft(ofTag tag: String) -> String {
        guard let plus = tag.firstIndex(of: "+") else { return tag }
        return String(tag[tag.index(after: plus)...].prefix { $0 != "-" })
    }

    /// The tag inside `.../engines/pumpkin/<tag>/pumpkin`, nil for any other program.
    static func tag(ofBinary path: String) -> String? {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count >= 4, parts[parts.count - 4] == "engines", parts[parts.count - 3] == "pumpkin" else { return nil }
        return parts[parts.count - 2]
    }

    /// The engine that saved a world with this version: the oldest one that reaches it. nil when it is newer than all of them.
    static func release(forWorldVersion v: Int) -> Release? { releases.last { $0.worldVersions.upperBound >= v } }

    static let releasesBase = "https://github.com/Pumpkin-MC/Pumpkin/releases/download"
    private static let userAgent = "OMNIServers/1 pumpkin-install"

    // MARK: Which file

    /// The release asset for this computer, nil where Pumpkin ships no build.
    static func assetName(os: String = currentOS, arch: String = currentArch) -> String? {
        switch (os, arch) {
        case ("macOS", "arm64"): "pumpkin-ARM64-macOS"
        case ("linux", "arm64"): "pumpkin-ARM64-Linux"
        case ("linux", "x64"): "pumpkin-X64-Linux"
        case ("windows", "arm64"): "pumpkin-ARM64-Windows.exe"
        case ("windows", "x64"): "pumpkin-X64-Windows.exe"
        default: nil   // Pumpkin has no Intel Mac build
        }
    }

    static var currentOS: String { "macOS" }
    static var currentArch: String {
        #if arch(arm64)
        "arm64"
        #else
        "x64"
        #endif
    }

    /// `+` in a tag must be percent-encoded in a download URL.
    static func downloadURL(tag: String, file: String) -> URL? {
        let t = tag.replacingOccurrences(of: "+", with: "%2B")
        return URL(string: "\(releasesBase)/\(t)/\(file)")
    }

    /// `checksums.sha256` lines are `<64 hex>  <file name>`.
    static func parseChecksums(_ text: String) -> [String: String] {
        var out: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard parts.count == 2, parts[0].count == 64, parts[0].allSatisfy(\.isHexDigit) else { continue }
            out[String(parts[1])] = parts[0].lowercased()
        }
        return out
    }

    // MARK: Where it lives

    static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "CraftPanel/engines/pumpkin", directoryHint: .isDirectory)
    }

    static func binaryURL(tag: String, root: URL = root) -> URL {
        root.appending(path: tag, directoryHint: .isDirectory).appending(path: "pumpkin")
    }

    /// This release's program when it is installed, else nil. Never another release: opening a world
    /// with a different engine changes the world for good.
    static func installedBinary(tag: String = pinnedTag, root: URL = root) -> URL? {
        let b = binaryURL(tag: tag, root: root)
        return FileManager.default.isExecutableFile(atPath: b.path) ? b : nil
    }

    // MARK: Install

    /// Puts a downloaded file in place if (and only if) its SHA-256 is the expected one.
    /// The download is never run before this check passes.
    static func place(downloaded file: URL, expectedSHA256: String, tag: String, root: URL = root) throws -> URL {
        let actual = try sha256Hex(file)
        guard actual.caseInsensitiveCompare(expectedSHA256) == .orderedSame else {
            throw ProvisionError.message("The OMNIHost engine download didn't match the checksum published with it, so OMNIServers deleted it rather than run it. Try again.")
        }
        let dest = binaryURL(tag: tag, root: root)
        let fm = FileManager.default
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Finished next to its final place, then renamed over it: a crash or a full disk half way
        // never leaves a broken engine where a working one was.
        let part = dest.deletingLastPathComponent().appending(path: ".pumpkin-\(UUID().uuidString.prefix(8))")
        defer { try? fm.removeItem(at: part) }
        try fm.copyItem(at: file, to: part)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: part.path)
        // A file saved by this app is not quarantined, but one copied in by hand may be.
        removexattr(part.path, "com.apple.quarantine", 0)
        guard rename(part.path, dest.path) == 0 else {
            throw ProvisionError.message("Couldn't put the OMNIHost engine in place. Check that your disk isn't full, then try again.")
        }
        return dest
    }

    /// Downloads and verifies this release unless it is already installed.
    static func ensureInstalled(tag: String = pinnedTag, root: URL = root, progress: @escaping @Sendable (ProvisionProgress) -> Void) async throws -> URL {
        if let b = installedBinary(tag: tag, root: root) {
            progress(ProvisionProgress(stage: "done", message: "OMNIHost engine is ready.", pct: 100))
            return b
        }
        guard let asset = assetName() else {
            throw ProvisionError.message("OMNIHost has no engine for this Mac yet (Pumpkin ships Apple Silicon builds only).")
        }
        guard let sumsURL = downloadURL(tag: tag, file: "checksums.sha256"),
              let binURL = downloadURL(tag: tag, file: asset) else {
            throw ProvisionError.message("Bad engine download address.")
        }
        progress(ProvisionProgress(stage: "fetch", message: "Finding the OMNIHost engine…", pct: nil))
        var sreq = URLRequest(url: sumsURL, timeoutInterval: 30)
        sreq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (sdata, sresp) = try await URLSession.shared.data(for: sreq)
        guard (sresp as? HTTPURLResponse)?.statusCode == 200,
              let sums = String(data: sdata, encoding: .utf8).map(parseChecksums),
              let expected = sums[asset] else {
            throw ProvisionError.message("Couldn't read the engine's checksum list from GitHub.")
        }
        progress(ProvisionProgress(stage: "download", message: "Downloading the OMNIHost engine (about 200 MB, once)…", pct: 0))
        var breq = URLRequest(url: binURL, timeoutInterval: 600)
        breq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (tmp, bresp) = try await URLSession.shared.download(for: breq)
        defer { try? FileManager.default.removeItem(at: tmp) }
        guard (bresp as? HTTPURLResponse)?.statusCode == 200 else {
            throw ProvisionError.message("Engine download failed (HTTP \((bresp as? HTTPURLResponse)?.statusCode ?? 0)).")
        }
        progress(ProvisionProgress(stage: "verify", message: "Verifying checksum…", pct: nil))
        let placed = try await Task.detached { try place(downloaded: tmp, expectedSHA256: expected, tag: tag, root: root) }.value
        progress(ProvisionProgress(stage: "done", message: "OMNIHost engine installed.", pct: 100))
        return placed
    }

    private static func sha256Hex(_ url: URL) throws -> String {
        guard let h = FileHandle(forReadingAtPath: url.path) else { throw ProvisionError.message("can't read download") }
        defer { try? h.close() }
        var hasher = SHA256()
        while let chunk = try h.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// `pumpkin.toml`: the settings OMNIServers writes before a server's first start. Pumpkin fills
/// in every other key itself (checked: a partial file is accepted and completed).
nonisolated enum PumpkinConfig {
    static let fileName = "pumpkin.toml"

    struct Settings: Sendable, Equatable {
        var motd: String
        var port: UInt16
        var maxPlayers: Int
        var gamemode: String
        var difficulty: String
        var seed: String
        /// Mojang sign-in for players. On unless the user knowingly turns it off.
        var onlineMode: Bool = true
        /// Folder name of the world. `world` unless a transferred server used another.
        var levelName: String = "world"
        var viewDistance: Int? = nil
        var simulationDistance: Int? = nil
        var whitelist: Bool = false
        var enforceWhitelist: Bool = false
        var hardcore: Bool = false
        var allowNether: Bool = true
        var spawnProtection: Int = 16
        var forceGamemode: Bool = false
        var opPermissionLevel: Int = 4
        var pvp: Bool = true
        /// Resource pack players are offered on join (server.properties `resource-pack`).
        var resourcePackURL: String = ""
        var resourcePackSHA1: String = ""
        var resourcePackForce: Bool = false
        var resourcePackPrompt: String = ""
    }

    /// `survival` -> `Survival`: Pumpkin wants the capitalised names.
    static func titleCase(_ s: String) -> String {
        guard let f = s.first else { return s }
        return f.uppercased() + s.dropFirst().lowercased()
    }

    /// A TOML basic string: quotes, backslashes and line breaks escaped.
    static func quoted(_ s: String) -> String {
        var out = "\""
        for c in s {
            switch c {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n", "\r": out += " "
            default: out.append(c)
            }
        }
        return out + "\""
    }

    static func render(_ s: Settings) -> String {
        let players = min(max(s.maxPlayers, 1), 1000)
        var lines: [String] = []
        let seed = s.seed.trimmingCharacters(in: .whitespacesAndNewlines)
        if !seed.isEmpty { lines.append("seed = \(quoted(seed))") }
        lines.append("default_difficulty = \(quoted(titleCase(s.difficulty)))")
        lines.append("default_gamemode = \(quoted(titleCase(s.gamemode)))")
        if s.levelName != "world" { lines.append("default_level_name = \(quoted(s.levelName))") }
        if s.whitelist { lines.append("white_list = true") }
        if s.enforceWhitelist { lines.append("enforce_whitelist = true") }
        if s.hardcore { lines.append("hardcore = true") }
        if !s.allowNether { lines.append("allow_nether = false") }
        if s.spawnProtection != 16 { lines.append("spawn_protection = \(min(max(s.spawnProtection, 0), 1000))") }
        if s.forceGamemode { lines.append("force_gamemode = true") }
        if s.opPermissionLevel != 4 { lines.append("op_permission_level = \(min(max(s.opPermissionLevel, 0), 4))") }
        lines.append("favicon_path = \"\(BrandingManager.iconFile)\"")   // the OMNIHost icon, or the one the user sets
        // Pumpkin sends anonymous heartbeats to its own server by default. Off for our users.
        lines.append("")
        lines.append("[telemetry]")
        lines.append("enabled = false")
        lines.append("")
        lines.append("[logging]")
        lines.append("color = false")   // plain text in the console tab
        lines.append("")
        lines.append("[networking.java]")
        lines.append("address = \"0.0.0.0:\(s.port)\"")
        lines.append("online_mode = \(s.onlineMode)")
        // Without this the engine still asks players to encrypt, which needs a Mojang sign-in (checked).
        lines.append("encryption = \(s.onlineMode)")
        lines.append("max_players = \(players)")
        if let v = s.viewDistance { lines.append("view_distance = \(min(max(v, 2), 32))") }
        if let v = s.simulationDistance { lines.append("simulation_distance = \(min(max(v, 2), 32))") }
        lines.append("motd = \(quoted(s.motd.isEmpty ? "A Minecraft Server" : s.motd))")
        lines.append("")
        // Bedrock listens on 19132 by default. Off until there is a switch for it.
        lines.append("[networking.bedrock]")
        lines.append("enabled = false")
        if !s.pvp {
            lines.append("")
            lines.append("[pvp]")
            lines.append("enabled = false")
        }
        let pack = s.resourcePackURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pack.isEmpty {
            lines.append("")
            lines.append("[resource_pack.java]")
            lines.append("enabled = true")
            lines.append("url = \(quoted(pack))")
            lines.append("sha1 = \(quoted(s.resourcePackSHA1.trimmingCharacters(in: .whitespaces)))")
            lines.append("prompt_message = \(quoted(s.resourcePackPrompt))")
            lines.append("force = \(s.resourcePackForce)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The Java port in `pumpkin.toml` text (`[networking.java]` `address = "host:port"`).
    static func javaPort(in toml: String) -> UInt16? {
        var inJava = false
        for raw in toml.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { inJava = (line == "[networking.java]"); continue }
            guard inJava, line.hasPrefix("address") else { continue }
            guard let q1 = line.firstIndex(of: "\""), let q2 = line[line.index(after: q1)...].firstIndex(of: "\"") else { return nil }
            let addr = line[line.index(after: q1)..<q2]
            guard let colon = addr.lastIndex(of: ":"), let p = UInt16(addr[addr.index(after: colon)...]), p != 0 else { return nil }
            return p
        }
        return nil
    }

    static func javaPort(serverDir: URL) -> UInt16? {
        guard let t = try? String(contentsOf: serverDir.appending(path: fileName), encoding: .utf8) else { return nil }
        return javaPort(in: t)
    }

    // MARK: Editing an existing file

    /// What Settings can change on a server. Everything else in `pumpkin.toml` is left alone.
    struct Editable: Sendable, Equatable {
        var onlineMode: Bool
        var motd: String
        var maxPlayers: Int
        var gamemode: String
        var difficulty: String
    }

    private static let javaSection = "networking.java"

    private static func headerName(_ line: String) -> String? {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("["), t.hasSuffix("]"), !t.hasPrefix("[[") else { return nil }
        return String(t.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
    }

    private static func keyName(_ line: String) -> String? {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard !t.hasPrefix("#"), let eq = t.firstIndex(of: "=") else { return nil }
        return t[..<eq].trimmingCharacters(in: .whitespaces)
    }

    /// The raw text after `key =` in `section` ("" is the top of the file), without a trailing comment.
    static func rawValue(in toml: String, section: String, key: String) -> String? {
        var current = ""
        for line in toml.components(separatedBy: "\n") {
            if let h = headerName(line) { current = h; continue }
            guard current == section, keyName(line) == key, let eq = line.firstIndex(of: "=") else { continue }
            var v = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if !v.hasPrefix("\""), let hash = v.firstIndex(of: "#") { v = v[..<hash].trimmingCharacters(in: .whitespaces) }
            return v
        }
        return nil
    }

    static func unquote(_ raw: String) -> String {
        guard raw.count >= 2, raw.hasPrefix("\""), raw.hasSuffix("\"") else { return raw }
        var out = "", escaped = false
        for c in raw.dropFirst().dropLast() {
            if escaped { out.append(c); escaped = false }
            else if c == "\\" { escaped = true }
            else { out.append(c) }
        }
        return out
    }

    /// `toml` with `key = raw` set in `section`: the line is replaced where it is, or added at the end of
    /// the section (or the section is added). Every other line stays byte for byte.
    static func setting(in toml: String, section: String, key: String, raw: String) -> String {
        var lines = toml.components(separatedBy: "\n")
        var current = "", sectionStart: Int? = nil, lastInSection: Int? = nil
        for (i, line) in lines.enumerated() {
            if let h = headerName(line) {
                current = h
                if h == section { sectionStart = i; lastInSection = i }
                continue
            }
            guard current == section else { continue }
            if keyName(line) == key { lines[i] = "\(key) = \(raw)"; return lines.joined(separator: "\n") }
            if !line.trimmingCharacters(in: .whitespaces).isEmpty { lastInSection = i }
        }
        let entry = "\(key) = \(raw)"
        if section.isEmpty {
            // Top-level keys must come before the first [section].
            let firstHeader = lines.firstIndex { headerName($0) != nil } ?? lines.count
            lines.insert(entry, at: firstHeader)
        } else if sectionStart != nil, let last = lastInSection {
            lines.insert(entry, at: last + 1)
        } else {
            while let l = lines.last, l.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
            lines += ["", "[\(section)]", entry, ""]
        }
        return lines.joined(separator: "\n")
    }

    /// The settings file's text, "" when there is none yet. Throws when it exists but can't be read,
    /// so nobody writes a fresh file over settings that are still there.
    static func text(serverDir: URL) throws -> String {
        let url = serverDir.appending(path: fileName)
        guard FileManager.default.fileExists(atPath: url.path) else { return "" }
        guard let t = try? String(contentsOf: url, encoding: .utf8) else {
            throw ProvisionError.message("This server's settings file (\(fileName)) can't be read, so OMNIServers left it alone. Restore a backup, or check the file.")
        }
        return t
    }

    /// The world's folder name.
    static func levelName(serverDir: URL) -> String {
        let t = (try? text(serverDir: serverDir)) ?? ""
        let n = rawValue(in: t, section: "", key: "default_level_name").map(unquote) ?? "world"
        return n.isEmpty || n.contains("/") || n.contains("\\") || n == "." || n == ".." ? "world" : n
    }

    static let controlSection = "networking.management"

    /// Where the running engine listens for OMNIServers (this Mac only), and the key it asks for.
    static func control(serverDir: URL) -> OmniHostControl.Endpoint? {
        guard let t = try? text(serverDir: serverDir),
              rawValue(in: t, section: controlSection, key: "enabled") == "true",
              let addr = rawValue(in: t, section: controlSection, key: "address").map(unquote),
              let port = addr.split(separator: ":").last.flatMap({ UInt16($0) }), port != 0,
              let secret = rawValue(in: t, section: controlSection, key: "secret").map(unquote), secret.count == 40 else { return nil }
        return OmniHostControl.Endpoint(port: port, secret: secret)
    }

    /// Everything OMNIServers needs in the file before a start: the icon, a save every minute (the
    /// engine's own default is five), and the control channel on a free port of this Mac only.
    static func prepare(serverDir: URL, controlPort: UInt16?) throws {
        let before = try text(serverDir: serverDir)
        var t = before
        if rawValue(in: t, section: "", key: "favicon_path") == nil {
            t = setting(in: t, section: "", key: "favicon_path", raw: quoted(BrandingManager.iconFile))
        }
        let ticks = rawValue(in: t, section: "world", key: "autosave_ticks")
        if ticks == nil || ticks == "6000" { t = setting(in: t, section: "world", key: "autosave_ticks", raw: "1200") }
        if let controlPort {
            let old = rawValue(in: t, section: controlSection, key: "secret").map(unquote) ?? ""
            let ok = old.count == 40 && old.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
            t = setting(in: t, section: controlSection, key: "enabled", raw: "true")
            t = setting(in: t, section: controlSection, key: "address", raw: quoted("127.0.0.1:\(controlPort)"))
            if !ok { t = setting(in: t, section: controlSection, key: "secret", raw: quoted(OmniHostControl.newSecret())) }
        }
        if t != before { try t.write(to: serverDir.appending(path: fileName), atomically: true, encoding: .utf8) }
    }

    static func read(serverDir: URL) -> Editable? {
        guard let t = try? String(contentsOf: serverDir.appending(path: fileName), encoding: .utf8) else { return nil }
        return read(toml: t)
    }

    static func read(toml t: String) -> Editable {
        let online = rawValue(in: t, section: javaSection, key: "online_mode") ?? "true"
        return Editable(
            onlineMode: online != "false",
            motd: rawValue(in: t, section: javaSection, key: "motd").map(unquote) ?? "",
            maxPlayers: rawValue(in: t, section: javaSection, key: "max_players").flatMap { Int($0) } ?? 20,
            gamemode: (rawValue(in: t, section: "", key: "default_gamemode").map(unquote) ?? "Survival").lowercased(),
            difficulty: (rawValue(in: t, section: "", key: "default_difficulty").map(unquote) ?? "Normal").lowercased())
    }

    /// Writes the editable settings into the server's `pumpkin.toml`.
    static func apply(_ e: Editable, serverDir: URL) throws {
        let url = serverDir.appending(path: fileName)
        var t = try text(serverDir: serverDir)
        t = setting(in: t, section: javaSection, key: "online_mode", raw: e.onlineMode ? "true" : "false")
        t = setting(in: t, section: javaSection, key: "encryption", raw: e.onlineMode ? "true" : "false")
        t = setting(in: t, section: javaSection, key: "motd", raw: quoted(e.motd.isEmpty ? "A Minecraft Server" : e.motd))
        t = setting(in: t, section: javaSection, key: "max_players", raw: String(min(max(e.maxPlayers, 1), 1000)))
        t = setting(in: t, section: "", key: "default_gamemode", raw: quoted(titleCase(e.gamemode)))
        t = setting(in: t, section: "", key: "default_difficulty", raw: quoted(titleCase(e.difficulty)))
        try t.write(to: url, atomically: true, encoding: .utf8)
    }
}
