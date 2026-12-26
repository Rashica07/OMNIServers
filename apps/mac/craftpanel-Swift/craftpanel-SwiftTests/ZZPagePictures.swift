import XCTest
import SwiftUI
import SwiftData
@testable import craftpanel_Swift

/// Every page of a server, every settings tab and the four windows: a picture of each, and nothing wider than its place.
/// Nothing is started, downloaded or opened: the servers only pretend and the versions are made up. (The Add-ons page
/// asks Modrinth for its list, as it does in the app.)
extension ZZSnapshotRender {
    private func pretendHome(running: Bool) throws -> (server: ServerRecord, view: (AnyView) -> AnyView) {
        let h = try home(3)
        let server = h.servers[1]
        let dir = URL(fileURLWithPath: server.path)
        try "server-port=25565\nmotd=Hello\nonline-mode=true\n".write(to: dir.appending(path: "server.properties"), atomically: true, encoding: .utf8)
        for folder in ["world", "plugins"] {
            try FileManager.default.createDirectory(at: dir.appending(path: folder), withIntermediateDirectories: true)
        }
        try Data().write(to: dir.appending(path: "world/level.dat"))
        if running {
            let rt = h.processes.runtime(for: server.id)
            for l in ["Steve joined the game", "Alex joined the game"] { rt.push(.stdout, "[12:00:09] [Server thread/INFO]: \(l)") }
            rt.pretend(.running, pid: getpid(), startedAt: Date().addingTimeInterval(-4320))
        }
        return (server, { AnyView($0.environment(h.processes).modelContainer(h.container)) })
    }

    private func page(_ section: ServerSection, _ server: ServerRecord, width: CGFloat) -> AnyView {
        // Without the cross-fade from the console, which a picture would catch halfway.
        AnyView(ServerDetailShell(server: server, pendingSection: .constant(section), width: width)
            .transaction { $0.animation = nil; $0.disablesAnimations = true })
    }

    func testRenderEveryPage() throws {
        defer { CPColor.palette = .dark; HealthStripPicture.sample = nil }
        HealthStripPicture.sample = PerfSample(ramMB: 2150, cpuPct: 12, tps: 20, mspt: 8.4)
        let wide = CGSize(width: 940, height: 900), small = CGSize(width: 640, height: 580)
        for section in ServerSection.allCases where section != .console && section != .chat {
            let (server, wrap) = try pretendHome(running: [.performance, .players, .network].contains(section))
            for (tag, size) in [("wide", wide), ("small", small)] {
                try render("page-\(section.rawValue)-\(tag)", pane(wrap(page(section, server, width: size.width - CPPane.inset * 2))), size: size)
            }
            CPColor.palette = .light
            try render("page-\(section.rawValue)-light", pane(wrap(page(section, server, width: wide.width - CPPane.inset * 2))), size: wide)
            CPColor.palette = .dark
        }
    }

    func testRenderEverySettingsTab() throws {
        defer { CPColor.palette = .dark }
        let (_, wrap) = try pretendHome(running: false)
        // Not Account: it shows this Mac's own remote-access token, which has no business in a picture file.
        for tab in AppSettingsView.Tab.allCases where tab != .account {
            for (tag, size) in [("wide", CGSize(width: 940, height: 900)), ("small", CGSize(width: 640, height: 580))] {
                try render("app-\(tab.rawValue)-\(tag)", pane(wrap(AnyView(AppSettingsView(tab: tab)))), size: size)
            }
            CPColor.palette = .light
            try render("app-\(tab.rawValue)-light", pane(wrap(AnyView(AppSettingsView(tab: tab)))), size: CGSize(width: 940, height: 900))
            CPColor.palette = .dark
        }
    }

    private func windows() throws -> [(String, AnyView)] {
        ChangeVersionSheet.listVersions = { _ in ["26.3", "26.2", "1.21.1"].map { VersionInfo(id: $0, kind: "release") } }
        let (server, wrap) = try pretendHome(running: false)
        let found = URL(fileURLWithPath: server.path)
        try Data().write(to: found.appending(path: "server.jar"))
        let empty = FileManager.default.temporaryDirectory.appending(path: "cp-empty-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        return [("window-add", wrap(AnyView(AddServerSheet(folder: found) { _ in }))),
                ("window-add-nothing", wrap(AnyView(AddServerSheet(folder: empty) { _ in }))),
                ("window-change-version", wrap(AnyView(ChangeVersionSheet(server: server)))),
                ("window-duplicate", wrap(AnyView(DuplicateServerSheet(server: server) { _ in }))),
                ("window-move", wrap(AnyView(TransferToOmniHostSheet(server: server))))]
    }

    func testRenderTheFourWindows() throws {
        let live = ChangeVersionSheet.listVersions
        defer { CPColor.palette = .dark; ChangeVersionSheet.listVersions = live }
        for (name, palette) in [("dark", CPPalette.dark), ("light", .light)] {
            CPColor.palette = palette
            for (window, view) in try windows() {
                try renderAsASheet("\(window)-\(name)", view)
            }
        }
    }

    /// A window as tall as a sheet would make it: what it asks for once what it loads has arrived.
    private func renderAsASheet(_ name: String, _ view: AnyView) throws {
        guard let dir = ProcessInfo.processInfo.environment["CP_SNAPSHOT_DIR"] else { throw XCTSkip("no dir") }
        let host = NSHostingView(rootView: view.font(CPFont.body()).cpControls().tint(CPColor.accent))
        host.frame = CGRect(x: 0, y: 0, width: 520, height: 900)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.appearance = NSAppearance(named: CPColor.palette.isLight ? .aqua : .darkAqua)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        host.layoutSubtreeIfNeeded()
        let fit = host.fittingSize
        XCTAssertEqual(fit.width, 520, accuracy: 0.5, "\(name) width")
        XCTAssertLessThanOrEqual(fit.height, 720, "\(name) is taller than a window should be")
        window.setContentSize(fit)
        host.frame = CGRect(origin: .zero, size: fit)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return XCTFail("no rep") }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return XCTFail("png") }
        try png.write(to: URL(fileURLWithPath: dir).appending(path: "\(name).png"))
    }

    /// The long pages from top to bottom, and the two kinds of question.
    func testRenderLongPagesAndQuestions() throws {
        defer { CPColor.palette = .dark }
        for (name, palette) in [("dark", CPPalette.dark), ("light", .light)] {
            CPColor.palette = palette
            for section in [ServerSection.settings, .players, .network] {
                let (server, wrap) = try pretendHome(running: section != .settings)
                try render("long-\(section.rawValue)-\(name)", pane(wrap(page(section, server, width: 940 - CPPane.inset * 2))),
                           size: CGSize(width: 940, height: 3600))
            }
            let (_, wrap) = try pretendHome(running: false)
            try render("long-general-\(name)", pane(wrap(AnyView(AppSettingsView(tab: .general)))), size: CGSize(width: 940, height: 2200))
            let ask = Question.restoreBackup, grant = PageAsk.routerPort(25565)
            try render("question-restore-\(name)", AnyView(CPDialog(icon: ask.icon, tone: .bad, title: ask.title, message: ask.message, buttons: [
                CPDialogButton(title: "Cancel") {}, CPDialogButton(title: ask.verb, variant: .danger) {}], cancel: 0, first: 0)),
                       size: CGSize(width: 420, height: 320))
            try render("question-router-\(name)", AnyView(CPDialog(icon: grant.icon, fromApp: true, title: grant.title, message: grant.message, buttons: [
                CPDialogButton(title: "Allow", variant: .primary) {}, CPDialogButton(title: "Don’t allow") {}], cancel: 1, first: 1)),
                       size: CGSize(width: 420, height: 360))
        }
    }

    /// Help, the command palette and the lock screen. (The menu-bar menu is macOS's own menu.)
    func testRenderHelpPaletteAndLock() throws {
        defer { CPColor.palette = .dark }
        let (server, wrap) = try pretendHome(running: false)
        for (name, palette) in [("dark", CPPalette.dark), ("light", .light)] {
            CPColor.palette = palette
            try render("other-help-\(name)", wrap(AnyView(HelpView(context: "network"))), size: CGSize(width: 760, height: 560))
            try render("other-palette-\(name)", wrap(AnyView(CommandPalette(servers: [server], onGoToServer: { _, _ in }, onOpenOverview: {},
                                                                            onOpenSettings: {}, onAddFolder: {}, onDismiss: {}))),
                       size: CGSize(width: 720, height: 520))
            try render("other-lock-\(name)", wrap(AnyView(LockScreenView(onUnlock: {}))), size: CGSize(width: 720, height: 520))
        }
    }

    /// The list of pages and the page beside it never push past the pane, on any page or settings tab.
    func testNoPageOrSettingsTabIsWiderThanItsPlace() throws {
        let live = ChangeVersionSheet.listVersions
        defer { ChangeVersionSheet.listVersions = live }
        func fits(_ view: AnyView, _ width: CGFloat, _ what: String) {
            let host = NSHostingController(rootView: view.font(CPFont.body()).cpControls())
            let got = host.sizeThatFits(in: CGSize(width: width, height: 700)).width
            XCTAssertLessThanOrEqual(got, width + 0.5, what)
        }
        for width in [623.0, 896] {
            for section in ServerSection.allCases {
                let (server, wrap) = try pretendHome(running: true)
                fits(wrap(page(section, server, width: width)), width, "\(section.rawValue) at \(width)")
            }
            for tab in AppSettingsView.Tab.allCases {
                let (_, wrap) = try pretendHome(running: false)
                fits(wrap(AnyView(AppSettingsView(tab: tab))), width, "settings \(tab.rawValue) at \(width)")
            }
        }
        for (name, view) in try windows() { fits(view, 520, name) }
    }

    /// design.md section 4: screens ask for a size by its role. A number written into one of these files fails here.
    func testNoScreenWritesItsOwnTextSize() throws {
        let views = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../craftpanel-Swift/Views").standardizedFileURL
        let screens = """
        SettingsView AppSettingsView PrivacySettings PlayersView SecurityCard BroadcastCard PlayerHistoryCard PlayerActivityCard NetworkView \
        PlayitCard ShareCard PortRulesCard MapView AutomationCard BrandingCard JvmArgsCard ManagementAPICard OmniHostSettingsCard \
        PluginConfigCard AddonsView ModsView BedrockResourcePacksView WorldsView BackupsView FilesView NBTEditorSheet PerformanceView \
        ServerMetricsHistoryCard AreaHistoryChart AddServerSheet ChangeVersionSheet DuplicateServerSheet TransferToOmniHostSheet CPWindow \
        HelpView CommandPalette LockScreenView SyntaxTextView JavaFixBanner UpdateBanner
        """.split(whereSeparator: \.isWhitespace)
        let own = try NSRegularExpression(pattern: #"CPFont\.(text|display)\(|\.system\(size:|\.font\(\.(largeTitle|title|title2|title3|headline|subheadline|body|callout|footnote|caption|caption2)\b|\.font\(\.system\("#)
        for screen in screens {
            let code = try String(contentsOf: views.appending(path: "\(screen).swift"), encoding: .utf8)
            for (n, line) in code.components(separatedBy: "\n").enumerated() where own.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                XCTFail("\(screen).swift:\(n + 1) writes its own size: \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
    }
}
