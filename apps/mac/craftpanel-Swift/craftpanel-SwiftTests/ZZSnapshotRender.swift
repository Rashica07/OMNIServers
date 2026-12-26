import XCTest
import SwiftUI
import SwiftData
@testable import craftpanel_Swift

/// Not an assertion test: renders key screens to PNG for visual review.
/// The pictures' pretend databases, kept until the run ends: a drawn page may still look something up (the Java
/// check) after the test that drew it has finished, and a database that is gone by then crashes the app.
@MainActor var keptContainers: [ModelContainer] = []

/// Only runs when CP_SNAPSHOT_DIR is set.
@MainActor
final class ZZSnapshotRender: XCTestCase {
    /// Always the default look, whatever theme this Mac has saved, and never a change to what is saved.
    override func setUp() async throws { ThemeStore.useScratch(); CPPaletteBox.shared.glass = true }

    func render<V: View>(_ name: String, _ view: V, size: CGSize = CGSize(width: 900, height: 700)) throws {
        guard let dir = ProcessInfo.processInfo.environment["CP_SNAPSHOT_DIR"] else { throw XCTSkip("no dir") }
        let host = NSHostingView(rootView: view.font(CPFont.text(13)).cpControls().tint(CPColor.accent)
            .frame(width: size.width, height: size.height))
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.appearance = NSAppearance(named: CPColor.palette.isLight ? .aqua : .darkAqua)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return XCTFail("no rep") }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return XCTFail("png") }
        try png.write(to: URL(fileURLWithPath: dir).appending(path: "\(name).png"))
    }

    /// A screen the way it sits in the app: on the content pane, over the picture.
    func pane<V: View>(_ view: V) -> some View {
        view.frame(maxWidth: .infinity, maxHeight: .infinity).cpPane(.content).padding(CPPane.inset).background(CPBackdrop())
    }

    func testRenderScreens() throws {
        try render("settings-java", pane(AppSettingsView(tab: .java)))
        for t in CPThemeID.allCases {
            for a in [CPAccentID.crimson, .teal] {
                ThemeStore.shared.set(t); ThemeStore.shared.set(a)
                try render("settings-\(t.rawValue)-\(a.rawValue)", pane(AppSettingsView(tab: .general)))
            }
        }
        ThemeStore.useScratch()
        CPPaletteBox.shared.glass = false
        try render("settings-noglass", pane(AppSettingsView(tab: .general)))
        CPPaletteBox.shared.glass = true
        try render("lock", LockScreenView {}.background(CPBackdrop()), size: CGSize(width: 900, height: 600))
    }

    /// Every shared control in every state, next to each other: compare with `controls-*` of the Windows/Linux app.
    func testRenderControls() throws {
        for (name, palette) in [("dark", CPPalette.dark), ("light", .light)] {
            CPColor.palette = palette
            try render("controls-\(name)", pane(ControlGallery()), size: CGSize(width: 1000, height: 980))
            try render("permission-\(name)", TunnelQuestionView(question: .init(serverID: UUID(), serverName: "Survival SMP", automatic: true, open: {})) { _ in },
                       size: CGSize(width: 360, height: 420))
            try render("permission-all-\(name)", TunnelQuestionView(question: .init(serverID: nil, serverName: nil, automatic: true, open: {})) { _ in },
                       size: CGSize(width: 360, height: 420))
            try render("confirm-\(name)", CPDialog(icon: "trash", tone: .bad, title: "Remove Survival SMP?", message: "Takes it out of the list. Your world and files stay on disk.",
                                                   buttons: [.init(title: "Cancel") {}, .init(title: "Remove", variant: .danger) {}], cancel: 0, first: 0), size: CGSize(width: 400, height: 230))
            try render("prompt-\(name)", CPPrompt(icon: "folder-plus", title: "New folder", label: "Name", text: .constant("world-2"), verb: "Create") { _ in }, size: CGSize(width: 400, height: 230))
        }
        CPColor.palette = .dark
    }

    func testRenderRamPicker() throws {
        var ram = 16384.0, players = 2
        try render("rampicker-over", RamPicker(ramMB: Binding(get: { ram }, set: { ram = $0 }), kind: .minigame,
                                               players: Binding(get: { players }, set: { players = $0 }), followsInitially: false)
                    .padding(20).background(CPColor.solid), size: CGSize(width: 520, height: 300))
    }

    func testRenderChatAndMap() throws {
        let container = try ModelContainer(for: ServerRecord.self, MetricSample.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        keptContainers.append(container)
        let dir = FileManager.default.temporaryDirectory.appending(path: "cp-chat-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let rec = ServerRecord(name: "MCServ", path: dir.path, serverType: .fabric, launchTarget: "server.jar",
                               mcVersion: "26.2", javaPath: "java", ramMB: 4096)
        container.mainContext.insert(rec)
        let rt = ServerRuntime(serverID: rec.id)
        for l in ["Steve joined the game", "Alex joined the game", "<Steve> anyone found diamonds yet?",
                  "<Alex> 3 so far, meet me at spawn", "Steve has made the advancement [Diamonds!]", "[Server] backup in 5 minutes",
                  ".BedrockBob joined the game", "<.BedrockBob> hi from my phone"] {
            rt.push(.stdout, "[12:00:00] [Server thread/INFO]: \(l)")
        }
        rt.appendChat(.mine, who: "Host", text: "welcome Bob!")
        try render("chat", pane(ChatView(server: rec, runtime: rt)).modelContainer(container), size: CGSize(width: 820, height: 600))
        try render("map-install", pane(MapView(server: rec, runtime: rt)).modelContainer(container), size: CGSize(width: 820, height: 620))
    }

    func testRenderMainWindow() throws {
        let container = try ModelContainer(for: ServerRecord.self, MetricSample.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        keptContainers.append(container)
        let dir = FileManager.default.temporaryDirectory.appending(path: "cp-shot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "server-port=25565\nmotd=Hello\nonline-mode=true\n".write(to: dir.appending(path: "server.properties"), atomically: true, encoding: .utf8)
        let a = ServerRecord(name: "Survival SMP", path: dir.path, serverType: .paper, launchTarget: "server.jar",
                             mcVersion: "1.21.1", javaPath: "java", ramMB: 4096)
        let b = ServerRecord(name: "Modded", path: dir.path, serverType: .fabric, launchTarget: "fabric-server-launch.jar",
                             mcVersion: "1.20.4", javaPath: "java", ramMB: 6144)
        container.mainContext.insert(a); container.mainContext.insert(b)
        let pm = ProcessManager()
        pm.runtime(for: a.id).push(.system, "[00:00:01] [Server thread/INFO]: Starting minecraft server version 1.21.1")
        pm.runtime(for: a.id).push(.stdout, "[00:00:05] [Server thread/INFO]: Done (3.2s)! For help, type \"help\"")
        try render("main-overview", ServerListView().background(CPBackdrop()).environment(pm).modelContainer(container), size: CGSize(width: 1200, height: 800))
        try render("welcome", pane(OverviewView(servers: []) { _, _ in }).environment(pm), size: CGSize(width: 1000, height: 700))
        CPColor.palette = .light
        try render("light-overview", ServerListView().background(CPBackdrop()).environment(pm).modelContainer(container), size: CGSize(width: 1200, height: 800))
        for section in [ServerSection.players, .network] {
            var pending: ServerSection? = section
            try render("light-\(section.rawValue)",
                       pane(ServerDetailShell(server: a, pendingSection: Binding(get: { pending }, set: { pending = $0 }), onServerRemoved: {}))
                        .environment(pm).modelContainer(container), size: CGSize(width: 940, height: 800))
        }
        CPColor.palette = .dark
        for section in ServerSection.allCases {
            var pending: ServerSection? = section
            try render("detail-\(section.rawValue)",
                       pane(ServerDetailShell(server: a, pendingSection: Binding(get: { pending }, set: { pending = $0 }), onServerRemoved: {}))
                        .environment(pm).modelContainer(container), size: CGSize(width: 940, height: 800))
        }
    }

    func testRenderBandProbe() throws {
        let container = try ModelContainer(for: ServerRecord.self, MetricSample.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        keptContainers.append(container)
        let dir = FileManager.default.temporaryDirectory.appending(path: "cp-shot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let a = ServerRecord(name: "Survival SMP", path: dir.path, serverType: .paper, launchTarget: "server.jar",
                             mcVersion: "1.21.1", javaPath: "java", ramMB: 4096)
        container.mainContext.insert(a)
        let pm = ProcessManager()
        UserDefaults.standard.set(true, forKey: "cp.sidebarCollapsed")
        defer { UserDefaults.standard.removeObject(forKey: "cp.sidebarCollapsed") }
        try render("band-probe-list", ServerListView().background(CPBackdrop()).environment(pm).modelContainer(container), size: CGSize(width: 1200, height: 800))
    }

    func testRenderCollapsedSelected() throws {
        try renderSelected("collapsed-selected", collapsed: true, size: CGSize(width: 1500, height: 900))
    }

    /// The smallest window the app allows.
    func testRenderSmallestWindow() throws {
        for section in [ServerSection.console, .network, .players] {
            try renderSelected("small-\(section.rawValue)", collapsed: false, size: CGSize(width: 900, height: 600), section: section)
        }
    }

    private func renderSelected(_ name: String, collapsed: Bool, size: CGSize, section: ServerSection = .console) throws {
        guard let dir = ProcessInfo.processInfo.environment["CP_SNAPSHOT_DIR"] else { throw XCTSkip("no dir") }
        let container = try ModelContainer(for: ServerRecord.self, MetricSample.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        keptContainers.append(container)
        let tmp = FileManager.default.temporaryDirectory.appending(path: "cp-shot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let a = ServerRecord(name: "Survival SMP", path: tmp.path, serverType: .paper, launchTarget: "server.jar",
                             mcVersion: "1.21.1", javaPath: "java", ramMB: 4096)
        container.mainContext.insert(a)
        UserDefaults.standard.set(collapsed, forKey: "cp.sidebarCollapsed")
        defer { UserDefaults.standard.removeObject(forKey: "cp.sidebarCollapsed") }
        let host = NSHostingView(rootView: ServerListView().font(CPFont.text(13)).cpControls().background(CPBackdrop()).environment(ProcessManager()).modelContainer(container).frame(width: size.width, height: size.height))
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // An open window would take the next picture's section for itself.
        defer { window.contentView = nil; window.close(); AppRouter.shared.destination = .overview }
        window.contentView = host
        window.appearance = NSAppearance(named: .darkAqua)
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        AppRouter.shared.destination = .server(a.id, section)
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir).appending(path: "\(name).png"))
    }

    func testRenderPerformanceChart() throws {
        let chart = VStack(alignment: .leading, spacing: 8) {
            let now = Int64(Date().timeIntervalSince1970)
            AreaHistoryChart(points: (0..<90).map { i in .init(ts: now - 300 + Int64(i) * 2, value: 1800 + 700 * sin(Double(i) / 9) + Double(i) * 8) },
                             color: CPColor.chart, yMax: 4096, formatValue: { String(format: "%.1f GB", $0 / 1024) },
                             detailed: true, window: (now - 300)...now)
        }.padding(20).background(CPColor.solid)
        try render("perf-chart", chart, size: CGSize(width: 800, height: 260))
    }
}

/// All states side by side. States that need a mouse or a key are drawn by passing them in where a control allows it.
private struct ControlGallery: View {
    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Button("Primary") {}.cpButton(.primary); Button("Secondary") {}; Button("Danger", role: .destructive) {}
                }
                HStack(spacing: 12) {
                    Button("Primary") {}.cpButton(.primary); Button("Secondary") {}; Button("Danger", role: .destructive) {}
                }.disabled(true)
                HStack(spacing: 12) {
                    Button("Small", icon: "plus") {}.cpButton(.primary, size: .sm); Button("Small", icon: "copy") {}.cpButton(size: .sm)
                    Button("Small") {}.cpButton(.danger, size: .sm); IconButton(icon: "trash", help: "Delete") {}
                    Button("Focus") {}.cpButton(size: .sm).cpFocusRing(CPPill, on: true)
                }
                HStack(spacing: 12) {
                    Button("Starting…") {}.cpButton(.primary, busy: true); Button("Checking…") {}.cpButton(busy: true); Button("Saving…") {}.cpButton(size: .sm, busy: true)
                }
                CPField(label: "Name", hint: "Shown in the list") { TextField(cp: "Survival SMP", text: .constant("")) }
                CPField(label: "Port", error: "Port 25565 is taken by “Modded”. Choose another one.") { TextField("", text: .constant("25565")) }
                CPField(label: "Turned off") { TextField("", text: .constant("Can't be changed now")).disabled(true) }
                CPSearchField(prompt: "Search versions", text: .constant("1.21"))
                HStack(spacing: 12) {
                    CPSelect(label: "Difficulty", selection: .constant("normal"), options: ["easy", "normal"], capitalized: true)
                    CPStepper(value: .constant(20), range: 1...200, label: "Players", tall: true)
                }
                CPSlider(value: .constant(4096), range: 1024...16384, step: 512, markers: [12288], label: "Memory")
                CPSegmentedPicker(selection: .constant(1), options: [(0, "Live", "terminal"), (1, "Log file", "file-text"), (2, "Errors", nil)])
                Toggle("Show snapshots", isOn: .constant(true)).toggleStyle(.cpCheck)
            }
            .frame(width: 430)
            VStack(alignment: .leading, spacing: 16) {
                CPSwitchRow(title: "Restart after a crash", hint: "Gives up after 3 crashes in 15 minutes.", divider: false, isOn: .constant(true))
                CPSwitchRow(title: "Back up after every stop", isOn: .constant(false))
                CPSwitchRow(title: "Turned off", isOn: .constant(true)).disabled(true)
                CPBanner(tone: .bad, title: "Couldn't start", message: "Another program uses port 25565.") { Button("Try again") {}.cpButton(size: .sm) }
                CPBanner(tone: .info, message: "Stop the server to switch worlds.")
                CPEmptyState(icon: "archive", title: "No backups yet", message: "A backup is a copy of the whole server.", compact: true) { Button("Back up now") {}.cpButton(.primary, size: .sm) }
                CPSkeleton(rows: 2)
                ToastView(item: .init(title: "Address copied", detail: "play.example.com", symbol: "copy", isError: false))
                ToastView(item: .init(title: "Steve joined", detail: "Survival SMP · 1 online", symbol: "user-plus", isError: false, serverID: UUID()))
                CPMenuList(items: [.init(title: "Copy invite", icon: "send"), .init(title: "Restart server", icon: "rotate", disabled: true), .line, .init(title: "Force kill", icon: "power", danger: true)], current: 0)
                    .background(CPColor.overlay, in: RoundedRectangle(cornerRadius: 18)).frame(width: 260)
            }
        }
        .padding(24)
    }
}
