import XCTest
import SwiftUI
import SwiftData
@testable import craftpanel_Swift

/// Pictures of the sidebar and the Overview with the same servers, in the same states, as `HomeTests` of the
/// Windows/Linux app draws them.
extension ZZSnapshotRender {
    /// One runs with a player, one is off, one crashed; further ones are off.
    func home(_ count: Int) throws -> (container: ModelContainer, servers: [ServerRecord], processes: ProcessManager) {
        let container = try ModelContainer(for: ServerRecord.self, MetricSample.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        keptContainers.append(container)
        let known: [(String, ServerType, String, UInt32)] = [
            ("MCServ", .fabric, "26.2", 4096), ("Survival SMP", .paper, "1.21.1", 6144), ("Modded", .neoforge, "1.21.1", 8192),
            ("The very long name of a server that nobody shortened", .paper, "1.20.4", 2048), ("Creative", .vanilla, "26.2", 4608)]
        let processes = ProcessManager()
        let servers = try known.prefix(count).enumerated().map { i, k in
            let dir = FileManager.default.temporaryDirectory.appending(path: "cp-home-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try "server-port=25565\nmax-players=20\n".write(to: dir.appending(path: "server.properties"), atomically: true, encoding: .utf8)
            let s = ServerRecord(name: k.0, path: dir.path, serverType: k.1, launchTarget: "server.jar", mcVersion: k.2, javaPath: "java", ramMB: k.3)
            s.createdAt = Date(timeIntervalSince1970: Double(i))
            container.mainContext.insert(s)
            return s
        }
        if let first = servers.first {
            let rt = processes.runtime(for: first.id)
            rt.push(.stdout, "[12:00:01] [Server thread/INFO]: Steve joined the game")
            rt.pretend(.running, pid: getpid(), startedAt: Date().addingTimeInterval(-4320))
        }
        if count > 2 { processes.runtime(for: servers[2].id).pretend(.crashed) }
        return (container, servers, processes)
    }

    private func window(_ name: String, count: Int = 3, size: CGSize = CGSize(width: 1180, height: 780)) throws {
        let h = try home(count)
        try render(name, ServerListView().background(CPBackdrop()).environment(h.processes).modelContainer(h.container), size: size)
    }

    func testRenderHome() throws {
        UserDefaults.standard.set(false, forKey: "cp.sidebarCollapsed")
        defer { UserDefaults.standard.removeObject(forKey: "cp.sidebarCollapsed"); CPColor.palette = .dark }
        try window("home-dark")
        try window("home-empty", count: 0)
        try window("home-one", count: 1)
        try window("home-small", size: CGSize(width: 900, height: 600))
        CPColor.palette = .light
        try window("home-light")
        CPColor.palette = .dark
        UserDefaults.standard.set(true, forKey: "cp.sidebarCollapsed")
        try window("home-rail")
    }

    func testRenderHomeCounts() throws {
        for count in [2, 4, 5] {
            let h = try home(count)
            try render("home-\(count)", pane(OverviewView(servers: h.servers) { _, _ in }).environment(h.processes), size: CGSize(width: 921, height: 780))
        }
        let h = try home(3)
        try render("home-ticked", pane(OverviewView(servers: h.servers, ticked: [h.servers[0].id, h.servers[1].id]) { _, _ in }).environment(h.processes),
                   size: CGSize(width: 921, height: 780))
    }

    /// Every state of a card and a row, from plain values, so both apps can be laid on top of each other.
    func testRenderHomeStates() throws {
        for (name, palette) in [("dark", CPPalette.dark), ("light", .light)] {
            CPColor.palette = palette
            try render("home-states-\(name)", pane(HomeGallery()), size: CGSize(width: 1000, height: 1150))
            try render("welcome-busy-\(name)", pane(WelcomeCard(message: "Downloading Minecraft 26.2…")), size: CGSize(width: 560, height: 620))
            try render("welcome-error-\(name)", pane(WelcomeCard(error: "No internet connection. Check it and try again.")), size: CGSize(width: 560, height: 700))
        }
        CPColor.palette = .dark
    }
}

extension ZZSnapshotRender {
    /// Where the ring lies on rows and segments. Tab itself can't be tried here: macOS only gives buttons the keyboard when
    /// "Keyboard navigation" is on in System Settings, and a test can't switch that on.
    func testRenderHomeFocus() throws {
        func ring(_ c: RectangleCornerRadii) -> UnevenRoundedRectangle { UnevenRoundedRectangle(cornerRadii: c, style: .circular) }
        try render("home-focus", pane(VStack(spacing: 24) {
            VStack(spacing: CPSidebar.gap) {
                ForEach(0..<3) { i in
                    let c = CPCorners.column(i, of: 3, chosen: nil, pill: 23)
                    SidebarRow(icon: "cube", title: "Row \(i + 1)", corners: c) {}.cpFocusRing(ring(.init(top: c.top, bottom: c.bottom)), on: i == 1, inside: true)
                }
            }
            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    let c = CPCorners.row(i, of: 3, chosen: nil), r = RectangleCornerRadii(left: c.left, right: c.right)
                    Text("Part \(i + 1)").frame(maxWidth: .infinity).frame(height: 40).background(CPColor.surface2, in: ring(r)).cpFocusRing(ring(r), on: i == 0)
                }
            }
        }.frame(width: 222)), size: CGSize(width: 300, height: 300))
    }
}

private struct HomeGallery: View {
    private let now = Date(timeIntervalSince1970: 100_000)

    private func facts(_ status: ServerStatus) -> ServerFacts {
        ServerFacts(name: "Survival SMP", kind: "Paper · 1.21.1", memoryMB: 6144, status: status, address: "192.168.1.20:25565", online: 1, most: 20,
                    usedMB: status == .starting ? nil : 2150, cpu: status == .starting ? nil : 12.4, startedAt: now.addingTimeInterval(status == .starting ? -8 : -4320))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: CPSidebar.gap) {
                    SidebarRow(icon: "gauge", title: "Overview", on: true, corners: CPCorners.column(0, of: 2, chosen: 0, pill: 23)) {}
                    SidebarRow(icon: "cube", title: "Play Minecraft", corners: CPCorners.column(1, of: 2, chosen: 0, pill: 23)) {}
                }
                let states: [ServerStatus] = [.running, .starting, .stopping, .crashed, .stopped]
                VStack(spacing: CPSidebar.gap) {
                    ForEach(0..<5) { i in SidebarServerRow(facts: facts(states[i]), on: i == 2, corners: CPCorners.column(i, of: 5, chosen: 2, pill: 23)) {} }
                }
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: CPSidebar.gap) {
                        ForEach(0..<5) { i in RailTile(server: facts(states[i]), on: i == 1, corners: CPCorners.column(i, of: 5, chosen: 1, pill: 23)) {} }
                    }
                    VStack(spacing: CPSidebar.gap) {
                        RailTile(icon: "gauge", corners: CPCorners.column(0, of: 2, chosen: nil, pill: 23), help: "Overview") {}
                        RailTile(icon: "gear", corners: CPCorners.column(1, of: 2, chosen: nil, pill: 23), help: "Settings") {}
                    }
                    VStack(alignment: .leading, spacing: 8) { ForEach(states, id: \.self) { StatePill(status: $0) } }
                }
            }
            .frame(width: 222, alignment: .leading)
            VStack(spacing: 20) {
                let states: [ServerStatus] = [.running, .stopped, .starting, .stopping, .crashed, .stopped]
                let rows = CPBlock.rows(6, width: 640, least: 260, most: 3), corners = CPCorners.block(rows)
                CPBlock(rows: rows) {
                    ForEach(0..<6) { i in ServerCard(facts: facts(states[i]), ticked: i == 5, corners: corners[i], now: now) }
                }
                ServerCard(facts: facts(.running), wide: true, now: now).fixedSize(horizontal: false, vertical: true)
                FleetTiles(servers: 3, running: 1, players: 1, usedMB: 4608, totalMB: 18432, width: 640)
                BulkBar(count: 2, running: .backUp, fits: { _ in true }, run: { _ in }, clear: {})
            }
        }
        .padding(24)
    }
}
