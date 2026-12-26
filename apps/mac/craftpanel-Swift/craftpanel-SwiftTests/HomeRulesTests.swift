import XCTest
import SwiftUI
import SwiftData
@testable import craftpanel_Swift

/// The rules behind the sidebar and the Overview. The Windows/Linux app has the same table (`HomeTests.cs`).
final class HomeRulesTests: XCTestCase {
    func testCardsShareTheRowsOut() {
        let table: [(Int, CGFloat, [Int])] = [(1, 830, [1]), (2, 830, [2]), (3, 830, [3]), (4, 830, [2, 2]), (5, 830, [3, 2]), (7, 830, [3, 2, 2]),
                                              (3, 787, [2, 1]), (3, 788, [3]), (3, 200, [1, 1, 1]), (0, 830, []), (3, 5000, [3])]
        for (count, width, rows) in table { XCTAssertEqual(CPBlock.rows(count, width: width, least: 260, most: 3), rows, "\(count) in \(width)") }
        for (width, rows) in [(692, [4]), (691, [2, 2]), (564, [2, 2])] as [(CGFloat, [Int])] {
            XCTAssertEqual(CPBlock.rows(4, width: width, least: 170, most: 4), rows)
        }
    }

    /// The Performance page's three tiles. 522 is the page in the smallest window (900 wide).
    func testPerformanceTilesStandTwoAndOneWhenNarrow() {
        for (width, rows) in [(522, [2, 1]), (607, [2, 1]), (608, [3])] as [(CGFloat, [Int])] {
            XCTAssertEqual(CPBlock.rows(3, width: width, least: 200, most: 3), rows, "\(width)")
        }
    }

    func testOnlyTheBlocksOwnCornersAreLarge() {
        /// Top left, top right, bottom right, bottom left.
        func corners(_ rows: [Int]) -> [[CGFloat]] { CPCorners.block(rows).map { [$0.topLeading, $0.topTrailing, $0.bottomTrailing, $0.bottomLeading] } }
        XCTAssertEqual(corners([1]), [[24, 24, 24, 24]])
        XCTAssertEqual(corners([3]), [[24, 6, 6, 24], [6, 6, 6, 6], [6, 24, 24, 6]])
        XCTAssertEqual(corners([3, 2]), [[24, 6, 6, 6], [6, 6, 6, 6], [6, 24, 6, 6], [6, 6, 6, 24], [6, 6, 24, 6]])
        XCTAssertEqual(corners([1, 1]), [[24, 24, 6, 6], [6, 6, 24, 24]])
    }

    func testTheChosenRowIsAPill() {
        func row(_ i: Int, _ n: Int, _ on: Int?) -> [CGFloat] { let c = CPCorners.column(i, of: n, chosen: on, pill: 23); return [c.top, c.bottom] }
        XCTAssertEqual((0..<4).map { row($0, 4, 1) }, [[20, 14], [23, 23], [14, 6], [6, 20]])
        XCTAssertEqual((0..<2).map { row($0, 2, nil) }, [[20, 6], [6, 20]])
    }

    func testAJobOnlyFitsServersInTheRightState() {
        for s in [ServerStatus.stopped, .crashed, .unknown] { XCTAssertTrue(ServerActions.Job.start.fits(s)); XCTAssertFalse(ServerActions.Job.stop.fits(s)) }
        for s in [ServerStatus.starting, .running] { XCTAssertFalse(ServerActions.Job.start.fits(s)); XCTAssertTrue(ServerActions.Job.stop.fits(s)) }
        XCTAssertFalse(ServerActions.Job.start.fits(.stopping)); XCTAssertFalse(ServerActions.Job.stop.fits(.stopping))
        for s in [ServerStatus.stopped, .starting, .running, .stopping, .crashed, .unknown] { XCTAssertTrue(ServerActions.Job.backUp.fits(s)) }
    }

    func testOneNoticeSaysHowAJobWent() {
        func said(_ job: ServerActions.Job, _ done: Int, _ failed: [String] = []) -> [String] { let s = ServerActions.summary(job, done: done, failed: failed); return [s.title, s.detail] }
        XCTAssertEqual(said(.start, 2), ["Starting 2 servers", ""])
        XCTAssertEqual(said(.stop, 1), ["Stopping 1 server", ""])
        XCTAssertEqual(said(.backUp, 3), ["3 servers backed up", ""])
        XCTAssertEqual(said(.start, 2, ["A: no"]), ["1 of 3 servers didn't start", "A: no"])
        XCTAssertEqual(said(.backUp, 0, ["A: no"]), ["1 of 1 server wasn't backed up", "A: no"])
        XCTAssertEqual(said(.backUp, 0, ["A: no", "B: no"]), ["2 of 2 servers weren't backed up", "A: no\nB: no"])
    }

    func testProgressSaysHowFarItIs() {
        XCTAssertEqual(ProvisionProgress(stage: "download", message: "Downloading…", pct: 40).line, "Downloading… 40%")
        XCTAssertEqual(ProvisionProgress(stage: "done", message: "Server ready", pct: 100).line, "Server ready")
        XCTAssertEqual(ProvisionProgress(stage: "unpack", message: "Unpacking").line, "Unpacking")
    }

    func testARowIsReadAsOneSentence() {
        var f = ServerFacts(name: "Modded", kind: "NeoForge · 1.21.1", memoryMB: 8192, status: .crashed)
        XCTAssertEqual(f.spoken, "Modded, NeoForge · 1.21.1, Crashed")
        f.status = .running; f.online = 1; f.most = 20
        XCTAssertEqual(f.spoken, "Modded, NeoForge · 1.21.1, Running, 1 of 20 players online")
        XCTAssertEqual(f.players, "1/20")
        f.most = nil
        XCTAssertEqual(f.spokenPlayers, "1 player online"); XCTAssertEqual(f.players, "1")
    }

    func testPortAndPlayersComeFromTheServersOwnFiles() throws {
        func read(_ file: String, _ text: String, _ type: ServerType = .paper) throws -> ServerLimits {
            let dir = FileManager.default.temporaryDirectory.appending(path: "cp-limits-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            try text.write(to: dir.appending(path: file), atomically: true, encoding: .utf8)
            return ServerLimits.read(dir.path, type)
        }
        XCTAssertEqual(try read("server.properties", "server-port=25570\nmax-players=12\n"), ServerLimits(port: 25570, players: 12))
        XCTAssertEqual(try read("server.properties", "motd=hi\n"), ServerLimits(port: 25565, players: nil))
        let toml = PumpkinConfig.render(.init(motd: "hi", port: 25571, maxPlayers: 7, gamemode: "survival", difficulty: "normal", seed: ""))
        XCTAssertEqual(try read("pumpkin.toml", toml, .omnihost), ServerLimits(port: 25571, players: 7))
        XCTAssertEqual(try read("server.properties", "motd=hi\n", .bedrock), ServerLimits(port: 19132, players: nil))
        XCTAssertEqual(try read("serverconfig.txt", "maxplayers=8\nport=7790\n", .terraria), ServerLimits(port: 7790, players: nil))
        XCTAssertEqual(try read("server.cfg", "# x\nendpoint_add_tcp \"0.0.0.0:30121\"\n", .fivem), ServerLimits(port: 30121, players: nil))
        XCTAssertEqual(try read("other.txt", "", .terraria), ServerLimits(port: 7777, players: nil))
        XCTAssertEqual(ServerLimits.read("/nowhere", .paper), ServerLimits())
    }

    /// Backs up two servers from the bar's command, with folders that hold nothing but a settings file.
    @MainActor func testBackingUpSeveralWorksOnEachServer() async throws {
        let h = try ZZSnapshotRender().home(3)
        defer { for s in h.servers { try? FileManager.default.removeItem(atPath: s.path) } }
        let ok = await ServerActions.shared.run(.backUp, on: [h.servers[1], h.servers[2]], in: h.processes)
        XCTAssertTrue(ok)
        for s in h.servers[1...] { XCTAssertEqual(BackupManager.list(dir: URL(fileURLWithPath: s.path)).count, 1, s.name) }
        XCTAssertEqual(BackupManager.list(dir: URL(fileURLWithPath: h.servers[0].path)).count, 0)
        XCTAssertNil(ServerActions.shared.running, "the other buttons have to work again")
    }
}
