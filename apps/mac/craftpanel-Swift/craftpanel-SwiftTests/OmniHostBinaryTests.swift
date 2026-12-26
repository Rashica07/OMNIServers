import XCTest
@testable import craftpanel_Swift

final class OmniHostAdapterTests: XCTestCase {
    private func tempDir() -> URL {
        let d = FileManager.default.temporaryDirectory.appending(path: "cp-omnihost-\(UUID().uuidString)", directoryHint: .isDirectory)
        try! FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private func makeExecutable(at f: URL, executable: Bool = true) {
        try! "#!/bin/sh\n".write(to: f, atomically: true, encoding: .utf8)
        try! FileManager.default.setAttributes([.posixPermissions: executable ? 0o755 : 0o644], ofItemAtPath: f.path)
    }

    func testDetectsPumpkinAndLegacyConfigFolders() {
        let a = tempDir(), b = tempDir(), c = tempDir()
        FileManager.default.createFile(atPath: a.appending(path: "pumpkin.toml").path, contents: Data())
        FileManager.default.createFile(atPath: b.appending(path: "omnihost.toml").path, contents: Data())
        XCTAssertNotNil(OmniHostAdapter.inspect(at: a))
        XCTAssertNotNil(OmniHostAdapter.inspect(at: b))
        XCTAssertNil(OmniHostAdapter.inspect(at: c))
    }

    func testResolveBinaryPrefersStoredAbsolutePath() {
        let dir = tempDir(), engineDir = tempDir()
        let stored = engineDir.appending(path: "stored")
        makeExecutable(at: stored)
        XCTAssertEqual(OmniHostAdapter.resolveBinary(launchTarget: stored.path, serverDir: dir, root: engineDir)?.path, stored.path)
    }

    /// Another release would change the world for good, so a missing engine is never swapped for one.
    func testAMissingEngineIsOnlyReplacedByTheSameRelease() throws {
        let dir = tempDir(), root = tempDir()
        let old = "0.2.2+26.3-26.60", gone = "/gone/engines/pumpkin/\(old)/pumpkin"
        func install(_ tag: String) throws {
            let f = PumpkinEngine.binaryURL(tag: tag, root: root)
            try FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
            makeExecutable(at: f)
        }
        try install(PumpkinEngine.pinnedTag)
        XCTAssertNil(OmniHostAdapter.resolveBinary(launchTarget: gone, serverDir: dir, root: root))
        XCTAssertTrue(OmniHostAdapter.missingEngineReason(launchTarget: gone, serverDir: dir).contains("26.3"))
        try install(old)
        XCTAssertEqual(OmniHostAdapter.resolveBinary(launchTarget: gone, serverDir: dir, root: root)?.path, PumpkinEngine.binaryURL(tag: old, root: root).path)
        XCTAssertNil(OmniHostAdapter.resolveBinary(launchTarget: "/gone/pumpkin", serverDir: dir, root: root))
    }

    func testResolveBinaryFindsRelativeFileInServerFolder() {
        let dir = tempDir()
        makeExecutable(at: dir.appending(path: "pumpkin"))
        XCTAssertEqual(OmniHostAdapter.resolveBinary(launchTarget: "pumpkin", serverDir: dir, root: tempDir())?.path, dir.appending(path: "pumpkin").path)
    }

    func testNonExecutableFileDoesNotCount() {
        let dir = tempDir()
        makeExecutable(at: dir.appending(path: "pumpkin"), executable: false)
        XCTAssertNil(OmniHostAdapter.resolveBinary(launchTarget: "pumpkin", serverDir: dir, root: tempDir()))
    }

    func testStartCommandRunsInServerFolderWithNoArguments() throws {
        let dir = tempDir(), engineDir = tempDir()
        let engine = engineDir.appending(path: "pumpkin"); makeExecutable(at: engine)
        let cfg = ServerConfig(path: dir, launchTarget: engine.path, javaPath: "", ramMB: 2048, serverType: .omnihost, jvmArgs: nil)
        let p = try XCTUnwrap(OmniHostAdapter.startCommand(config: cfg, root: tempDir()))
        XCTAssertEqual(p.executableURL?.path, engine.path)
        XCTAssertEqual(p.currentDirectoryURL?.path, dir.path)
        XCTAssertEqual(p.arguments, [])
    }

    func testStartCommandIsNilWithoutAnyEngine() {
        let cfg = ServerConfig(path: tempDir(), launchTarget: "/gone/pumpkin", javaPath: "", ramMB: 2048, serverType: .omnihost, jvmArgs: nil)
        XCTAssertNil(OmniHostAdapter.startCommand(config: cfg, root: tempDir()))
    }

    // Lines copied from a real run of the 0.2.2+26.3-26.60 binary.
    func testParseStatusFromRealPumpkinLogLines() {
        XCTAssertEqual(OmniHostAdapter.parseStatus("11:55:09  INFO Loading minecraft:overworld"), .unknown)
        XCTAssertEqual(OmniHostAdapter.parseStatus("11:55:09  INFO Server is now running. Connect using port: Java Edition: 0.0.0.0:25599"), .running)
        XCTAssertEqual(OmniHostAdapter.parseStatus("11:55:13  WARN Received interrupt signal; stopping server..."), .stopping)
        XCTAssertEqual(OmniHostAdapter.parseStatus("thread 'main' panicked at src/main.rs:1:1"), .crashed)
    }

    func testServerTypeUsesNoJava() {
        XCTAssertFalse(ServerType.omnihost.usesJava)
    }
}
