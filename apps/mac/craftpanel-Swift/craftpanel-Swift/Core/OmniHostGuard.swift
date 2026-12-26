import Foundation

/// Looks after an OMNIHost server's world: checks before every start, puts a spare copy back when the
/// main world file is broken, and keeps damaged map files instead of letting the engine write over them.
nonisolated enum OmniHostGuard {
    /// Below this much free space a start is refused: the engine can't save on a full disk, and says so too late.
    static let minimumFreeBytes: Int64 = 500_000_000
    static let damagedDir = "omnihost-damaged"

    enum Problem: LocalizedError, Equatable {
        case diskFull(free: Int64)
        case worldFileBroken
        case needsUpdate(from: String, to: String)
        case newerWorld
        case tooOld(oldest: String)

        var errorDescription: String? {
            switch self {
            case .diskFull(let free):
                "Your disk is almost full (\(OmniHostTransfer.format(free)) free). The server couldn't save the world, so OMNIServers didn't start it. Free up some space, then try again."
            case .worldFileBroken:
                "This world's main file (level.dat) is damaged, and so is its spare copy. Open Backups and restore the latest backup. Nothing was changed."
            case .needsUpdate(let from, let to):
                "This world is still on Minecraft \(from), and this server is on \(to). Open Settings and choose Update world: OMNIServers makes a backup first."
            case .newerWorld:
                "This world was saved by a newer version of OMNIHost than this server has. Update the server in Settings (or update OMNIServers), then start it again. Nothing was changed."
            case .tooOld(let oldest):
                "This world is from before Minecraft \(oldest), which is the oldest OMNIHost can take over. Open it once in Minecraft \(oldest) or newer, then try again. Nothing was changed."
            }
        }
    }

    // MARK: Which engine a world belongs to

    /// A small file inside the world with the tag of the engine that runs it, so it travels with
    /// every backup and copy.
    static let stampName = ".omnihost-engine"

    static func stamp(world: URL, tag: String) {
        guard FileManager.default.fileExists(atPath: world.path) else { return }
        try? tag.write(to: world.appending(path: stampName), atomically: true, encoding: .utf8)
    }

    /// The tag of the engine whose own map format this world is in. nil: not in that format, or unknown to us.
    static func writerTag(world: URL) -> String? {
        guard hasEngineMapFiles(world: world) else { return nil }
        if let s = try? String(contentsOf: world.appending(path: stampName), encoding: .utf8) {
            let tag = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if !tag.isEmpty { return tag }
        }
        return worldVersion(world: world).flatMap(PumpkinEngine.release(forWorldVersion:))?.tag
    }

    /// The engine to give a server folder that is being added.
    static func engine(forFolder dir: URL) -> PumpkinEngine.Release {
        let world = dir.appending(path: PumpkinConfig.levelName(serverDir: dir), directoryHint: .isDirectory)
        if let r = writerTag(world: world).flatMap(PumpkinEngine.release(tag:)) { return r }
        guard let v = worldVersion(world: world) else { return PumpkinEngine.current }
        return PumpkinEngine.releases.first { $0.worldVersions.contains(v) } ?? PumpkinEngine.current
    }

    // MARK: Before a start

    /// Throws when starting could harm the world. Returns lines for the console about anything it repaired.
    static func check(serverDir: URL, engineTag: String?, free: Int64? = nil) throws -> [String] {
        let available = free ?? OmniHostTransfer.freeBytes(at: serverDir)
        guard available >= minimumFreeBytes else { throw Problem.diskFull(free: available) }
        let level = PumpkinConfig.levelName(serverDir: serverDir)
        OmniHostUpdate.recover(serverDir: serverDir, level: level)
        let world = serverDir.appending(path: level, directoryHint: .isDirectory)
        var notes: [String] = []
        if let n = try repairLevelFile(world: world) { notes.append(n) }
        if let engineTag, let release = PumpkinEngine.release(tag: engineTag) {
            let v = worldVersion(world: world)
            if hasEngineMapFiles(world: world) {
                // The engine only opens its own map format when this very release wrote it.
                if v == nil {
                    notes.append("This world's main file is missing. The engine makes a new one, so the seed, time and game rules start over; what was built stays. A backup brings them back.")
                } else if let writer = writerTag(world: world), writer != release.tag {
                    let known = PumpkinEngine.releases.map(\.tag)
                    guard let w = known.firstIndex(of: writer), let r = known.firstIndex(of: release.tag), w > r else { throw Problem.newerWorld }
                    throw Problem.needsUpdate(from: PumpkinEngine.minecraft(ofTag: writer), to: release.minecraft)
                } else if writerTag(world: world) == nil {
                    throw Problem.newerWorld
                }
            } else if let v {   // the standard format: the engine converts it by itself
                if v > release.worldVersions.upperBound { throw Problem.newerWorld }
                if v < release.worldVersions.lowerBound { throw Problem.tooOld(oldest: release.oldestWorld) }
            }
        }
        notes += keepDamagedMapFiles(serverDir: serverDir, world: world, free: available)
        return notes
    }

    // MARK: level.dat

    /// The save version in a `level.dat`, nil when the file is missing or damaged.
    static func worldVersion(levelFile: URL) -> Int? {
        guard let d = try? Data(contentsOf: levelFile), let nbt = Gzip.decompress(d) else { return nil }
        // An NBT int: type 3, the name's length, the name, then four bytes.
        guard let r = nbt.range(of: Data([3, 0, 11]) + Data("DataVersion".utf8)), nbt.distance(from: r.upperBound, to: nbt.endIndex) >= 4 else { return nil }
        return nbt[r.upperBound..<nbt.index(r.upperBound, offsetBy: 4)].reduce(0) { $0 << 8 | Int($1) }
    }

    static func worldVersion(world: URL) -> Int? { worldVersion(levelFile: world.appending(path: "level.dat")) }

    /// The engine keeps the save before last in `level.dat_old` but never reads it back. This does.
    static func repairLevelFile(world: URL) throws -> String? {
        let fm = FileManager.default
        let main = world.appending(path: "level.dat"), spare = world.appending(path: "level.dat_old")
        let exists = fm.fileExists(atPath: main.path)
        guard exists || fm.fileExists(atPath: spare.path) else { return nil }   // no world yet
        if worldVersion(levelFile: main) != nil { return nil }
        guard worldVersion(levelFile: spare) != nil else {
            if !exists { return nil }
            throw Problem.worldFileBroken
        }
        if exists { try fm.moveItem(at: main, to: world.appending(path: "level.dat_damaged-\(Int(Date().timeIntervalSince1970))")) }
        try fm.copyItem(at: spare, to: main)
        return "This world's main file was damaged, so OMNIServers put its spare copy back. The damaged file was kept."
    }

    // MARK: Map files (.pump)

    static func mapFiles(world: URL) -> [URL] {
        guard let en = FileManager.default.enumerator(at: world.appending(path: "dimensions"), includingPropertiesForKeys: nil) else { return [] }
        return en.compactMap { $0 as? URL }.filter { $0.pathExtension == "pump" }
    }

    static func hasEngineMapFiles(world: URL) -> Bool { !mapFiles(world: world).isEmpty }

    /// Reads a map file's table of contents (256 bytes, then 1024 pairs of place and length): false when it
    /// points past the end of the file or isn't one at all. An empty file, or one that was never finished, is fine.
    static func looksWhole(_ file: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? h.close() }
        guard let size = try? h.seekToEnd(), size > 0 else { return true }
        try? h.seek(toOffset: 0)
        let head = [UInt8]((try? h.read(upToCount: 8448)) ?? Data())
        if head.allSatisfy({ $0 == 0 }) { return size <= 8448 }
        guard head.count == 8448, Array(head[0..<4]) == Array("PUMP".utf8) else { return false }
        func u32(_ i: Int) -> UInt64 { UInt64(head[i]) << 24 | UInt64(head[i + 1]) << 16 | UInt64(head[i + 2]) << 8 | UInt64(head[i + 3]) }
        for i in stride(from: 256, to: 8448, by: 8) {
            let place = u32(i), length = u32(i + 4)
            if place == 0 && length == 0 { continue }
            if place < 33 || place * 256 + length > size { return false }
        }
        return true
    }

    /// The engine quietly makes new terrain where a map file is broken and saves it over the old one.
    /// Keep a copy first, so nothing is lost for good, and say so.
    static func keepDamagedMapFiles(serverDir: URL, world: URL, free: Int64) -> [String] {
        let bad = mapFiles(world: world).filter { !looksWhole($0) }
        guard !bad.isEmpty else { return [] }
        let fm = FileManager.default
        let folder = serverDir.appending(path: damagedDir).appending(path: String(Int(Date().timeIntervalSince1970)), directoryHint: .isDirectory)
        var kept = 0, room = free - minimumFreeBytes
        for f in bad {
            let size = Int64((try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            guard size <= room, let rel = ServerFileCollector.relativePath(of: f, from: serverDir) else { continue }
            let dest = folder.appending(path: rel)
            try? fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            if (try? fm.copyItem(at: f, to: dest)) != nil { kept += 1; room -= size }
        }
        return ["\(bad.count) part\(bad.count == 1 ? "" : "s") of this world's map \(bad.count == 1 ? "is" : "are") damaged. The engine will make new land there. "
                + "To get your buildings back, stop the server and restore a backup. \(kept == bad.count ? "The damaged files were" : "\(kept) of the damaged files were") kept in \(damagedDir)."]
    }

    // MARK: After a save

    /// Waits until no world file has changed for a moment: older engines say "saved" just before the last bytes are written.
    static func waitUntilQuiet(world: URL, limit: TimeInterval = 15) async {
        let end = Date().addingTimeInterval(limit)
        var last = fingerprint(world: world)
        while Date() < end {
            try? await Task.sleep(for: .milliseconds(700))
            let now = fingerprint(world: world)
            if now == last { return }
            last = now
        }
    }

    /// Every file of the world with its size and time: two equal ones mean nothing was written in between.
    static func fingerprint(world: URL) -> [String: Date] {
        var out: [String: Date] = [:]
        guard let en = FileManager.default.enumerator(at: world, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]) else { return out }
        for case let u as URL in en {
            var fresh = URL(fileURLWithPath: u.path)
            fresh.removeAllCachedResourceValues()
            let v = try? fresh.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            out[u.path + "#\(v?.fileSize ?? 0)"] = v?.contentModificationDate
        }
        return out
    }

    /// Did the last run end by itself with everything saved? Read from the end of the engine's own log.
    static func endedCleanly(serverDir: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: serverDir.appending(path: "logs/latest.log")) else { return false }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: size > 2048 ? size - 2048 : 0)
        let tail = String(decoding: (try? h.readToEnd()) ?? Data(), as: UTF8.self)
        return tail.contains("The server has stopped")
    }
}

/// Moves a world to a newer engine, which is one way: a checked backup first, then the old engine turns a
/// COPY into the standard Minecraft format, and only a finished copy takes the world's place. The new engine
/// reads that format on its next start.
nonisolated enum OmniHostUpdate {
    static let staging = ".omnihost-update"
    private static func oldName(_ level: String) -> String { ".omnihost-before-\(level)" }

    /// The release a server should move to: when its engine is older, or when its world still is (after an
    /// old backup was restored, say). nil when both are current, or it runs its own program.
    static func available(serverDir: URL, launchTarget: String) -> PumpkinEngine.Release? {
        guard let tag = PumpkinEngine.tag(ofBinary: launchTarget), PumpkinEngine.release(tag: tag) != nil else { return nil }
        if tag != PumpkinEngine.pinnedTag { return PumpkinEngine.current }
        let world = serverDir.appending(path: PumpkinConfig.levelName(serverDir: serverDir), directoryHint: .isDirectory)
        guard let writer = OmniHostGuard.writerTag(world: world), writer != tag, PumpkinEngine.release(tag: writer) != nil else { return nil }
        return PumpkinEngine.current
    }

    /// A power cut between the two renames below leaves the world under its waiting name: put it back.
    static func recover(serverDir: URL, level: String) {
        let fm = FileManager.default
        let world = serverDir.appending(path: level), old = serverDir.appending(path: oldName(level))
        guard fm.fileExists(atPath: old.path), !fm.fileExists(atPath: world.path) else { return }
        try? fm.moveItem(at: old, to: world)
    }

    /// Returns the new engine's program. The caller stores it only after this returns.
    static func run(serverDir: URL, launchTarget: String, engines: URL = PumpkinEngine.root, progress: @escaping @Sendable (String) -> Void) async throws -> URL {
        guard PumpkinEngine.tag(ofBinary: launchTarget) != nil else {
            throw ProvisionError.message("This server uses its own engine program, so OMNIServers can't update it.")
        }
        let level = PumpkinConfig.levelName(serverDir: serverDir)
        recover(serverDir: serverDir, level: level)
        let world = serverDir.appending(path: level, directoryHint: .isDirectory)
        // Before anything else: with only the spare main file left, the world would look like it isn't there.
        _ = try OmniHostGuard.repairLevelFile(world: world)

        // The world decides which old engine is needed, not the server: a restored backup can be older.
        var old: URL?
        if OmniHostGuard.hasEngineMapFiles(world: world) {
            guard let tag = OmniHostGuard.writerTag(world: world), PumpkinEngine.release(tag: tag) != nil else { throw OmniHostGuard.Problem.newerWorld }
            if tag != PumpkinEngine.pinnedTag { old = try await PumpkinEngine.ensureInstalled(tag: tag, root: engines) { progress($0.message) } }
        } else if let v = OmniHostGuard.worldVersion(world: world), v < PumpkinEngine.current.worldVersions.lowerBound {
            throw OmniHostGuard.Problem.tooOld(oldest: PumpkinEngine.current.oldestWorld)
        }
        let new = try await PumpkinEngine.ensureInstalled(root: engines) { progress($0.message) }
        let engine = old
        try await Task.detached(priority: .userInitiated) {
            try convert(serverDir: serverDir, level: level, engine: engine, progress: progress)
        }.value
        return new
    }

    private static func convert(serverDir: URL, level: String, engine: URL?, progress: (String) -> Void) throws {
        let fm = FileManager.default
        let world = serverDir.appending(path: level, directoryHint: .isDirectory)
        guard fm.fileExists(atPath: world.path) else { return }   // never started: nothing to move

        let need = OmniHostTransfer.size(of: world) * 3 + OmniHostGuard.minimumFreeBytes
        let free = OmniHostTransfer.freeBytes(at: serverDir)
        guard free >= need else {
            throw ProvisionError.message("Updating needs about \(OmniHostTransfer.format(need)) free for a backup and a copy of the world, and \(OmniHostTransfer.format(free)) is free. Nothing was changed.")
        }

        progress("Backing up first…")
        let b = try BackupManager.backupNow(dir: serverDir, label: "before the OMNIHost update", trigger: "pre-update") { _ in }
        guard try BackupManager.verifyAndRecord(dir: serverDir, id: b.id) else {
            throw ProvisionError.message("The safety backup didn't pass its check, so OMNIServers stopped before touching the world.")
        }
        guard let engine else { return }   // in the standard format already, or on the new engine

        progress("Updating a copy of the world…")
        let stage = serverDir.appending(path: staging, directoryHint: .isDirectory)
        try? fm.removeItem(at: stage)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        try fm.copyItem(at: serverDir.appending(path: PumpkinConfig.fileName), to: stage.appending(path: PumpkinConfig.fileName))
        let copy = stage.appending(path: level, directoryHint: .isDirectory)
        try fm.copyItem(at: world, to: copy)   // a clone on APFS: instant
        try? fm.removeItem(at: copy.appending(path: OmniHostGuard.stampName))
        let before = OmniHostGuard.mapFiles(world: world).count
        let r = try Subprocess.run(engine.path, ["--convert-world", "anvil"], cwd: stage, timeout: 6 * 3600)
        let left = OmniHostGuard.mapFiles(world: copy).count
        guard r.status == 0, !r.timedOut, left == 0, OmniHostGuard.worldVersion(world: copy) != nil else {
            let why = OmniHostLog.firstError(in: r.stdoutString + r.stderrString) ?? "\(before - left) of \(before) map files were converted"
            throw ProvisionError.message("The world couldn't be updated (\(why)). Your world was not changed, and the backup was kept.")
        }

        progress("Putting the updated world in place…")
        let aside = serverDir.appending(path: oldName(level))
        if fm.fileExists(atPath: aside.path) { try fm.removeItem(at: aside) }   // the world is in place and backed up
        try fm.moveItem(at: world, to: aside)
        do { try fm.moveItem(at: copy, to: world) } catch {
            try? fm.moveItem(at: aside, to: world)
            throw ProvisionError.message("The updated world couldn't be put in place, so the old one was put back: \(error.localizedDescription)")
        }
        try? fm.removeItem(at: aside)   // the checked backup has it
    }
}
