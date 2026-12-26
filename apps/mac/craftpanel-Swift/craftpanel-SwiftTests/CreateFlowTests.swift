import SwiftData
import SwiftUI
import XCTest
@testable import craftpanel_Swift

/// The "New server" window and the EULA. Nothing here downloads or accepts anything: the makers are made up.
@MainActor
final class CreateFlowTests: XCTestCase {
    private struct Broken: LocalizedError { var errorDescription: String? { "It broke." } }

    private func scratch() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appending(path: "cp-create-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    /// Remembers what was ordered.
    private final class Orders { var all: [CreateOrder] = [] }

    private func outside(_ orders: Orders = Orders(), folder: URL? = nil, versions: [VersionInfo] = [.init(id: "26.4-rc-2", kind: "snapshot"), .init(id: "26.3", kind: "release"), .init(id: "1.21", kind: "release")],
                         allowed: Bool = true, fail: Bool = false) throws -> CreateModel.Outside {
        let permission = CreatePermission(defaults: TunnelPermission.scratchDefaults("omni.tests.create.\(UUID().uuidString)"))
        if allowed { permission.allow() }
        return .init(versions: { _ in versions }, packs: { q in q == "none" ? [] : [.init(projectID: "a", title: "Pack A", description: "", iconURL: nil, downloads: 1)] },
                     make: { o, _ in
                         orders.all.append(o)
                         if fail {
                             try FileManager.default.createDirectory(at: o.dir, withIntermediateDirectories: true)
                             try "half".write(to: o.dir.appending(path: "server.jar"), atomically: true, encoding: .utf8)
                             throw Broken()
                         }
                         return ServerRecord(name: o.name, path: o.dir.path, serverType: .paper, launchTarget: "server.jar", mcVersion: "26.3", javaPath: "java", ramMB: o.ramMB)
                     },
                     permission: permission, memory: { SystemMemory(totalMB: 65536, availableMB: 40000, memoryType: nil, chip: "", cores: 10) }, folder: try folder ?? scratch())
    }

    /// At the Setup step, with everything but the EULA.
    private func ready(_ choice: String = "paper", _ outside: CreateModel.Outside) async -> CreateModel {
        let m = CreateModel(outside: outside)
        m.choose(choice)
        while !m.last { await m.loadVersions(); if m.step == .pack { await m.searchPacks(); m.choose(m.packs[0]) }; m.next() }
        m.ramMB = 4096
        return m
    }

    private func until(_ what: @autoclosure () -> Bool) async throws {
        for _ in 0..<200 where !what() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(what())
    }

    // MARK: The EULA

    func testNothingIsBuiltWithoutTheEula() async throws {
        let dir = try scratch()
        func refuses(_ work: () async throws -> Void) async {
            do { try await work(); XCTFail("built without the EULA") } catch { XCTAssertTrue(error.localizedDescription.contains("EULA"), "\(error)") }
            XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path))
        }
        for loader in Loader.allCases {
            await refuses { _ = try await Provisioner.create(CreateSpec(loader: loader, mcVersion: "1.21", loaderVersion: nil, dir: dir, name: "x", ramMB: 1024, javaPath: "java"), eulaAccepted: false) { _ in XCTFail("started") } }
        }
        await refuses { _ = try await Modpacks.create(projectID: "x", dir: dir, name: "x", ramMB: 1024, javaPath: "java", takenPorts: [], eulaAccepted: false) { _ in XCTFail("started") } }
        await refuses { _ = try await QuickServer.create(existing: [], baseDir: dir, eulaAccepted: false) { _ in XCTFail("started") } }
        for id in ["paper", "vanilla", "fabric", "neoforge", "forge", "gamemode", "modpack"] {
            await refuses { _ = try await ServerMaker.make(CreateOrder(choice: id, version: "1.21", packID: "x", name: "x", dir: dir, ramMB: 1024, javaPath: "java", eulaAccepted: false)) { _ in XCTFail("started") } }
        }
    }

    func testWhichServersNeedTheEula() {
        let all = CreateFlow.groups.flatMap(\.choices).map(\.id)
        XCTAssertEqual(all.filter(CreateFlow.needsEula), ["paper", "vanilla", "fabric", "neoforge", "forge", "bedrock", "gamemode", "modpack"])
        XCTAssertEqual(all.filter(CreateFlow.needsJava), ["paper", "vanilla", "fabric", "neoforge", "forge", "gamemode", "modpack"])
        XCTAssertEqual(all.filter(CreateFlow.hasWorldSettings), ["omnihost", "paper", "vanilla", "fabric", "neoforge", "forge", "bedrock"])
    }

    /// Also a guard for later: another place that writes the yes would go round the question.
    func testTheYesIsWrittenInOnePlace() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "craftpanel-Swift")
        let files = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)!.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThan(files.count, 50)
        let writers = try files.filter { try String(contentsOf: $0, encoding: .utf8).contains("eula=true\\n") }.map(\.lastPathComponent)
        XCTAssertEqual(writers, ["Eula.swift"])
        let callers = try files.filter { try String(contentsOf: $0, encoding: .utf8).contains("Eula.write(") }.map(\.lastPathComponent).sorted()
        XCTAssertEqual(callers, ["Modpacks.swift", "Provisioner.swift", "ServerRuntime.swift"])
    }

    func testWritingTheYesKeepsOtherLines() throws {
        let dir = try scratch(), file = dir.appending(path: "eula.txt")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Eula.write(in: dir)
        XCTAssertTrue(try String(contentsOf: file, encoding: .utf8).hasSuffix("\neula=true\n"))
        try "#By changing\n#Date\neula=false\n".write(to: file, atomically: true, encoding: .utf8)
        try Eula.write(in: dir)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "#By changing\n#Date\neula=true\n")
    }

    func testCreateWaitsForTheTick() async throws {
        let orders = Orders()
        for id in ["paper", "gamemode", "modpack"] {
            let m = await ready(id, try outside(orders))
            XCTAssertFalse(m.eula, id)
            XCTAssertEqual(m.missing, "Accept the EULA first", id)
            m.next(); await m.make()
            XCTAssertEqual(m.step, .setup, id); XCTAssertTrue(orders.all.isEmpty, id)
        }
        let m = await ready("paper", try outside(orders))
        m.eula = true
        XCTAssertNil(m.missing)
        m.next()
        try await until(orders.all.count == 1)
        XCTAssertTrue(orders.all[0].eulaAccepted)
        XCTAssertFalse(CreateModel(outside: try outside()).eula, "the next window starts unticked")
        let omni = await ready("omnihost", try outside(orders))
        XCTAssertNil(omni.missing)
        omni.next()
        try await until(orders.all.count == 2)
        XCTAssertFalse(orders.all[1].eulaAccepted, "nobody was asked, so nobody said yes")
    }

    func testTheWelcomeCardWaitsForTheTickToo() async throws {
        var made: [Bool] = []
        let permission = CreatePermission(defaults: TunnelPermission.scratchDefaults("omni.tests.quick"))
        func card() -> QuickCreate { QuickCreate(permission: permission) { _, eula, _ in made.append(eula); throw Broken() } }
        let q = card()
        XCTAssertFalse(q.eula)
        await q.press()
        XCTAssertFalse(q.asking); XCTAssertTrue(made.isEmpty)
        q.eula = true
        await q.press()
        XCTAssertTrue(q.asking, "the first server asks before downloading"); XCTAssertTrue(made.isEmpty)
        await q.answer(false)
        XCTAssertTrue(q.refused); XCTAssertTrue(made.isEmpty)
        await q.press(); await q.answer(true)
        XCTAssertEqual(made, [true]); XCTAssertEqual(q.error, "It broke."); XCTAssertFalse(q.busy)
        await q.press()
        XCTAssertEqual(made, [true, true], "asked only once")
        XCTAssertFalse(card().eula)
    }

    // MARK: Download and run

    func testDownloadQuestion() async throws {
        let orders = Orders(), o = try outside(orders, allowed: false)
        let m = await ready("paper", o)
        m.eula = true; m.next()
        guard case .download = m.question else { return XCTFail("not asked") }
        m.answer(false)
        XCTAssertNil(m.question); XCTAssertTrue(m.refused); XCTAssertEqual(m.step, .setup); XCTAssertTrue(orders.all.isEmpty)
        m.next()
        guard case .download = m.question else { return XCTFail("pressing again asks again") }
        m.answer(true)
        try await until(orders.all.count == 1)
        XCTAssertFalse(o.permission.mustAsk(hasServers: false))
        // Whoever has a server already isn't asked.
        let other = try outside(orders, allowed: false), n = await ready("paper", other)
        n.hasServers = true; n.eula = true; n.next()
        try await until(orders.all.count == 2)
        XCTAssertNil(n.question)
    }

    func testMemoryQuestionComesFirst() async throws {
        let orders = Orders(), m = await ready("paper", try outside(orders, allowed: false))
        m.eula = true; m.ramMB = 65536; m.next()
        guard case .memory = m.question else { return XCTFail("not asked") }
        m.answer(true)
        guard case .download = m.question else { return XCTFail("the second question got lost") }
        XCTAssertTrue(orders.all.isEmpty)
        m.answer(true)
        try await until(orders.all.count == 1)
        m.question = nil
        let back = await ready("paper", try outside(orders))
        back.eula = true; back.ramMB = 65536; back.next(); back.answer(false)
        XCTAssertNil(back.question); XCTAssertEqual(back.step, .setup); XCTAssertEqual(orders.all.count, 1)
    }

    func testQuestionNamesJavaOnlyWhereItIsNeeded() {
        XCTAssertTrue(CreatePermission.message(java: true).contains("Java"))
        XCTAssertFalse(CreatePermission.message(java: false).contains("Java"))
    }

    // MARK: The way through

    func testStepsBackAndForth() async throws {
        let m = CreateModel(outside: try outside())
        XCTAssertEqual(m.choice, "paper"); XCTAssertEqual(m.steps, [.type, .version, .setup])
        m.back(); XCTAssertEqual(m.step, .type)
        m.next(); XCTAssertEqual(m.step, .version); XCTAssertNotNil(m.missing)
        await m.loadVersions()
        XCTAssertEqual(m.version, "26.3", "the newest stable one"); XCTAssertNil(m.missing)
        m.choose(version: "1.21"); m.next(); m.back(); await m.loadVersions()
        XCTAssertEqual(m.version, "1.21", "going back keeps what was chosen")
        m.back(); m.choose("terraria"); XCTAssertEqual(m.steps, [.type, .setup])
        m.next(); XCTAssertTrue(m.last); XCTAssertNil(m.missing); XCTAssertEqual(m.name, "My Terraria Server")
        XCTAssertEqual(CreateModel(.gameMode, outside: try outside()).step, .mode)
        XCTAssertEqual(CreateModel(.modpack, outside: try outside()).step, .pack)
        XCTAssertEqual(CreateModel(.gameMode, outside: try outside()).place, 1)
    }

    func testWhatThisMacCantRunCantBeChosen() throws {
        let m = CreateModel(outside: try outside())
        m.choose("bedrock"); m.choose("fivem")
        XCTAssertEqual(m.choice, "paper")
        XCTAssertNil(CreateFlow.cannot("bedrock", mac: false))
    }

    func testNameFollowsTheChoiceUntilItIsTyped() async throws {
        let m = CreateModel(outside: try outside())
        m.choose("fabric"); XCTAssertEqual(m.name, "My Fabric Server")
        m.choose("gamemode"); m.choose(CreateFlow.gameModes[1]); XCTAssertEqual(m.name, "My Skyblock Server")
        m.name = "Ours"; m.choose("paper"); XCTAssertEqual(m.name, "Ours")
        m.name = " "; m.next(); await m.loadVersions(); m.next()
        XCTAssertEqual(m.missing, "Give it a name")
    }

    func testLateAnswerIsDropped() async throws {
        var o = try outside()
        o.versions = { loader in
            try await Task.sleep(for: .milliseconds(loader == .paper ? 150 : 1))
            return [.init(id: loader.rawValue, kind: "release")]
        }
        let m = CreateModel(outside: o)
        m.next(); try await Task.sleep(for: .milliseconds(20))
        m.back(); m.choose("fabric"); m.next()
        try await until(!m.loadingVersions)
        XCTAssertEqual(m.version, "fabric")
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(m.version, "fabric"); XCTAssertEqual(m.versions.map(\.id), ["fabric"])
    }

    func testSearchNeverHidesTheChosenVersion() async throws {
        let m = CreateModel(outside: try outside())
        m.next(); await m.loadVersions()
        m.versionQuery = "1.21"; XCTAssertEqual(m.version, "1.21")
        m.versionQuery = "rc"; XCTAssertNil(m.version); XCTAssertEqual(m.missing, "Pick a version")
        m.unstable = true; XCTAssertEqual(m.version, "26.4-rc-2")
        m.versionQuery = ""; m.unstable = false; XCTAssertEqual(m.version, "26.3")
    }

    func testErrorsAreShownAndTriedAgain() async throws {
        var o = try outside(); var broken = true
        o.versions = { _ in if broken { throw Broken() }; return [.init(id: "1", kind: "release")] }
        o.packs = { _ in throw Broken() }
        let m = CreateModel(outside: o)
        m.next(); await m.loadVersions()
        try await until(m.versionsError != nil)
        XCTAssertEqual(m.versionsError, "It broke."); XCTAssertEqual(m.missing, "Pick a version")
        broken = false; await m.loadVersions(again: true)
        XCTAssertNil(m.versionsError); XCTAssertEqual(m.version, "1")
        let p = CreateModel(.modpack, outside: o); await p.searchPacks()
        XCTAssertEqual(p.packsError, "It broke."); XCTAssertEqual(p.missing, "Pick a modpack")
    }

    // MARK: Folders

    func testAfterAnErrorNothingIsLostAndTheNextTryHasAFreeFolder() async throws {
        let orders = Orders(), folder = try scratch(), m = await ready("paper", try outside(orders, folder: folder, fail: true))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "opening the window makes no folder")
        m.name = "Survival"; m.world.seed = "42"; m.eula = true; m.ramMB = 3072; m.followsMemory = false
        await m.make()
        XCTAssertEqual(m.step, .setup); XCTAssertEqual(m.error, "It broke.")
        XCTAssertEqual(m.name, "Survival"); XCTAssertEqual(m.world.seed, "42"); XCTAssertTrue(m.eula); XCTAssertEqual(m.ramMB, 3072); XCTAssertFalse(m.followsMemory)
        XCTAssertEqual(m.dir.lastPathComponent, "Survival-2")
        await m.make()
        XCTAssertEqual(orders.all.map(\.dir.lastPathComponent), ["Survival", "Survival-2"])
        XCTAssertEqual(try String(contentsOf: folder.appending(path: "Survival/server.jar"), encoding: .utf8), "half", "the first folder is left alone")
    }

    func testFolderNames() {
        let base = URL(fileURLWithPath: "/x")
        func f(_ n: String, _ taken: Set<String> = []) -> String { CreateFlow.folder(n, in: base) { taken.contains($0.lastPathComponent) }.lastPathComponent }
        XCTAssertEqual(f("My Server"), "My-Server"); XCTAssertEqual(f("  a & b/../c  "), "a-b-c"); XCTAssertEqual(f("../.."), "server")
        XCTAssertEqual(f("Žuti_1"), "Žuti_1"); XCTAssertEqual(f("a", ["a", "a-2"]), "a-3")
    }

    // MARK: Lists, corners, sizes

    func testNewestFirst() {
        func ids(_ v: [String]) -> [String] { Provisioner.newestFirst(v.map { .init(id: $0, kind: "release") }).map(\.id) }
        XCTAssertEqual(ids(["1.9", "26.4-rc-1", "1.21.11", "26.4", "26.4.1", "1.10", "26.4-rc-2", "1.21.11-pre5", "1.21"]),
                       ["26.4.1", "26.4", "26.4-rc-2", "26.4-rc-1", "1.21.11", "1.21.11-pre5", "1.21", "1.10", "1.9"])
        let forge = Provisioner.newestFirst([.init(id: "1.20.1-47.4.0", kind: "beta"), .init(id: "1.20.1-47.2.0", kind: "release"), .init(id: "1.8.9-11.15.1", kind: "release"), .init(id: "1.8.9-11.15.1", kind: "beta"),
                                             .init(id: "1.7.2-10.1", kind: "beta"), .init(id: "1.7.2-10.1", kind: "release")])
        XCTAssertEqual(forge.map(\.id), ["1.20.1-47.4.0", "1.20.1-47.2.0", "1.8.9-11.15.1", "1.7.2-10.1"])
        XCTAssertEqual(forge.map(\.kind), ["beta", "release", "release", "release"])
    }

    /// The same table as `CreateTests.Corners` in the Windows/Linux app: top left, top right, bottom right, bottom left.
    func testCornersBesideAChosenCard() {
        func corners(_ rows: [Int], _ chosen: Int?) -> [[Int]] {
            CPCorners.block(rows, chosen: chosen).map { [Int($0.topLeading), Int($0.topTrailing), Int($0.bottomTrailing), Int($0.bottomLeading)] }
        }
        XCTAssertEqual(corners([1, 2, 2], nil), [[24, 24, 6, 6], [6, 6, 6, 6], [6, 6, 6, 6], [6, 6, 6, 24], [6, 6, 24, 6]])
        XCTAssertEqual(corners([1, 2, 2], 1), [[24, 24, 6, 14], [24, 24, 24, 24], [14, 6, 6, 14], [14, 14, 6, 24], [6, 6, 24, 6]])
        XCTAssertEqual(corners([1, 2, 2], 0), [[24, 24, 24, 24], [14, 14, 6, 6], [14, 14, 6, 6], [6, 6, 6, 24], [6, 6, 24, 6]])
        XCTAssertEqual(corners([2], 1), [[24, 14, 14, 24], [24, 24, 24, 24]])
    }

    func testWindowFitsTheScreen() {
        XCTAssertEqual(CreateServerWizard.height(screen: 1080), 720); XCTAssertEqual(CreateServerWizard.height(screen: 700), 620); XCTAssertEqual(CreateServerWizard.height(screen: 400), 520)
    }

    // MARK: Keys, in a real window

    private func press(_ window: NSWindow) async throws {
        for kind in [NSEvent.EventType.keyDown, .keyUp] {
            let e = try XCTUnwrap(NSEvent.keyEvent(with: kind, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                   context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
            if kind == .keyUp || !window.performKeyEquivalent(with: e) { window.sendEvent(e) }
        }
        try await Task.sleep(for: .milliseconds(80))
    }

    private func show(_ m: CreateModel) async throws -> NSWindow {
        let container = try ModelContainer(for: ServerRecord.self, MetricSample.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 700, height: 720), styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: CreateServerWizard(m) { _ in }.environment(ProcessManager()).modelContainer(container))
        w.makeKeyAndOrderFront(nil)
        addTeardownBlock { @MainActor in w.close() }
        try await Task.sleep(for: .milliseconds(200))
        return w
    }

    func testEnterGoesOnButNeverPastTheEula() async throws {
        let orders = Orders(), m = CreateModel(outside: try outside(orders)), w = try await show(m)
        try await press(w)
        XCTAssertEqual(m.step, .version, "Enter is Next")
        try await until(m.version != nil)
        try await Task.sleep(for: .milliseconds(80))
        try await press(w)
        XCTAssertEqual(m.step, .setup)
        try await press(w)
        XCTAssertEqual(m.step, .setup); XCTAssertNil(m.question); XCTAssertTrue(orders.all.isEmpty); XCTAssertFalse(m.eula)
        m.eula = true; m.ramMB = 4096; m.followsMemory = false
        try await Task.sleep(for: .milliseconds(80))
        try await press(w)
        try await until(orders.all.count == 1)
    }

    func testEnterInTheModpackSearchDoesNotGoOn() async throws {
        let m = CreateModel(.modpack, outside: try outside()), w = try await show(m)
        try await until(!m.packs.isEmpty)
        m.choose(m.packs[0])
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertNil(m.missing)
        try await press(w)
        XCTAssertEqual(m.step, .pack)
    }

    // MARK: What was asked reaches the server

    /// The same table as `TheOrderBecomesTheRightDownload` in the Windows/Linux app.
    func testTheOrderBecomesTheRightDownload() throws {
        let dir = URL(fileURLWithPath: "/d")
        for (choice, version, minecraft, build) in [("paper", "1.21.11", "1.21.11", nil), ("vanilla", "26.4", "26.4", nil), ("fabric", "1.20.4", "1.20.4", nil),
                                                    ("neoforge", "21.1.172", "1.21.1", "21.1.172"), ("forge", "1.20.1-47.4.0", "1.20.1", "1.20.1-47.4.0")] as [(String, String, String, String?)] {
            let s = try ServerMaker.spec(CreateOrder(choice: choice, version: version, name: "Ours", dir: dir, ramMB: 3072, javaPath: "/j/java", eulaAccepted: true))
            XCTAssertEqual(s.loader.rawValue, choice); XCTAssertEqual(s.mcVersion, minecraft); XCTAssertEqual(s.loaderVersion, build)
            XCTAssertEqual(s.dir, dir); XCTAssertEqual(s.name, "Ours"); XCTAssertEqual(s.ramMB, 3072); XCTAssertEqual(s.javaPath, "/j/java")
        }
    }

    func testFirstSettingsReachTheServer() throws {
        let dir = try scratch()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "server-port=25565\nmotd=x\ngamemode=survival\ndifficulty=easy\nmax-players=20\nlevel-seed=\n".write(to: dir.appending(path: "server.properties"), atomically: true, encoding: .utf8)
        ServerMaker.firstSettings(CreateOrder(choice: "paper", version: "1.21", name: "Ours", dir: dir, ramMB: 3072, javaPath: "java",
                                              world: .init(seed: "42", gamemode: "creative", difficulty: "hard", motd: "Hi", maxPlayers: 7), takenPorts: [25565], eulaAccepted: true))
        let p = Properties.load(dir: dir)
        XCTAssertEqual(["level-seed", "gamemode", "difficulty", "motd", "max-players"].map { p.get($0) }, ["42", "creative", "hard", "Hi", "7"])
        let port = try XCTUnwrap(p.get("server-port").flatMap { Int($0) })
        XCTAssertNotEqual(port, 25565)      // that one is taken
        XCTAssertEqual(p.get("rcon.port"), String(port + 10))
    }
}
