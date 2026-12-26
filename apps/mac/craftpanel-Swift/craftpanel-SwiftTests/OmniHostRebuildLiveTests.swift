import XCTest
@testable import craftpanel_Swift

/// Runs the real engines, so it only runs when asked:
/// `TEST_RUNNER_OMNI_ENGINES=<folder with <tag>/pumpkin>` and `TEST_RUNNER_OMNI_WORLD=<server folder made by 0.2.2,
/// stopped, with stone at 0 150 0>`. Works on copies; nothing here touches a real server.
@MainActor
final class OmniHostRebuildLiveTests: XCTestCase {
    private var engines: URL!, dir: URL!
    private let pm = ProcessManager()

    override func setUp() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let e = env["OMNI_ENGINES"], let w = env["OMNI_WORLD"] else { throw XCTSkip("needs the real engines") }
        engines = URL(fileURLWithPath: e)
        dir = FileManager.default.temporaryDirectory.appending(path: "omni-live-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: w), to: dir)
        let port = try XCTUnwrap(OmniHostControl.freePort())
        let toml = dir.appending(path: "pumpkin.toml")
        try PumpkinConfig.setting(in: PumpkinConfig.text(serverDir: dir), section: "networking.java", key: "address", raw: "\"127.0.0.1:\(port)\"")
            .write(to: toml, atomically: true, encoding: .utf8)
    }

    override func tearDown() async throws {
        pm.forceKillAll()
        if let dir { try? FileManager.default.removeItem(at: dir) }
    }

    private func server(_ release: PumpkinEngine.Release) -> ServerRecord {
        ServerRecord(name: "live", path: dir.path, serverType: .omnihost, launchTarget: PumpkinEngine.binaryURL(tag: release.tag, root: engines).path,
                     mcVersion: release.minecraft, javaPath: "", ramMB: 1024)
    }

    private func wait(_ rt: ServerRuntime, _ s: ServerStatus, _ seconds: Int = 60) async throws {
        for _ in 0..<(seconds * 10) where rt.snapshot.status != s { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(rt.snapshot.status, s, rt.lines.suffix(12).map(\.text).joined(separator: "\n"))
    }

    private func backUp(_ id: UUID) async throws -> Bool {
        let dir = dir!
        return try await pm.withSavesPaused(id) {
            try await Task.detached {
                let b = try BackupManager.backupNow(dir: dir, label: nil, trigger: "manual") { _ in }
                return try BackupManager.verifyAndRecord(dir: dir, id: b.id)
            }.value
        }
    }

    func testOldEngineThenUpdateThenCrashThenReattach() async throws {
        let old = PumpkinEngine.releases.last!, new = PumpkinEngine.current
        var rec = server(old)
        var rt = pm.runtime(for: rec.id)
        try pm.start(rec); try await wait(rt, .running)
        let control = try XCTUnwrap(PumpkinConfig.control(serverDir: dir))
        let alive = await OmniHostControl.isAlive(control); XCTAssertTrue(alive)
        let ping = await OmniHostControl.answersPing(port: try XCTUnwrap(PumpkinConfig.javaPort(serverDir: dir))); XCTAssertTrue(ping)
        let ok = try await backUp(rec.id); XCTAssertTrue(ok)
        try pm.stop(rec.id); try await wait(rt, .stopped)
        XCTAssertTrue(OmniHostGuard.endedCleanly(serverDir: dir))

        rec = server(new); rt = pm.runtime(for: rec.id)
        XCTAssertThrowsError(try pm.start(rec)) { XCTAssertEqual($0 as? OmniHostGuard.Problem, .needsUpdate(from: old.minecraft, to: new.minecraft)) }
        XCTAssertEqual(OmniHostUpdate.available(serverDir: dir, launchTarget: rec.launchTarget), new)
        rec.launchTarget = try await OmniHostUpdate.run(serverDir: dir, launchTarget: rec.launchTarget, engines: engines) { print("update:", $0) }.path
        try pm.start(rec); try await wait(rt, .running)
        try rt.writeStdin("forceload add 0 0"); try await Task.sleep(for: .seconds(3))
        try rt.writeStdin("execute if block 0 150 0 minecraft:stone"); try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(rt.lines.contains { $0.text.contains("Test passed") })
        let ok2 = try await backUp(rec.id); XCTAssertTrue(ok2)
        print("console:\n" + rt.lines.map(\.text).filter { !$0.contains("█") }.joined(separator: "\n"))
        XCTAssertNil(OmniHostUpdate.available(serverDir: dir, launchTarget: rec.launchTarget))

        kill(try XCTUnwrap(rt.snapshot.pid), SIGKILL); try await wait(rt, .crashed)
        try pm.start(rec); try await wait(rt, .running)

        // A second manager stands in for OMNIServers after a restart.
        let again = ProcessManager(); again.adoptAll(records: [rec])
        let rt2 = again.runtime(for: rec.id)
        XCTAssertEqual(rt2.snapshot.status, .running)
        let paused = try await rt2.pauseSaves(); XCTAssertTrue(paused); rt2.resumeSaves()
        try again.stop(rec.id); try await wait(rt2, .stopped)
        print("reattached:\n" + rt2.lines.map(\.text).joined(separator: "\n"))
    }

    func testAFrozenServerIsNoticedAndEnded() async throws {
        let rec = server(PumpkinEngine.releases.last!)
        let rt = pm.runtime(for: rec.id)
        try pm.start(rec); try await wait(rt, .running)
        try await Task.sleep(for: .seconds(35))   // the first answer arms it
        kill(try XCTUnwrap(rt.snapshot.pid), SIGSTOP)
        let began = Date()
        for _ in 0..<400 where !rt.isHung { try await Task.sleep(for: .seconds(1)) }
        print("frozen noticed after", Int(Date().timeIntervalSince(began)), "s")
        XCTAssertTrue(rt.isHung)
        rt.endHung(); try await wait(rt, .crashed)
    }
}
