import SwiftUI
import SwiftData

/// One server's whole detail pane: a persistent header (name, type/version
/// badges, status, Start/Stop) with an underline tab bar below it, and the
/// selected tab's content under that — direct port of `ServerDetail.tsx`'s
/// own `<header>` + `<Tabs>` shape.
///
/// Replaces the earlier design of a *third* NavigationSplitView column
/// listing sections — per explicit direction, that read as "3-column app",
/// not OMNIServers. This is the real Tauri shape: one sidebar (servers) +
/// one content pane that owns its own tab bar, not three stacked panes.
struct ServerDetailShell: View {
    let server: ServerRecord
    /// Set by the command palette's "Server → Tab" commands — the tab to
    /// land on. A `Binding` (not a plain value) so this can clear it
    /// immediately after applying: that's what makes "consume exactly
    /// once" correct regardless of whether this is a fresh instance (a
    /// different server was selected) or the same instance getting a new
    /// value (palette-jumping to another tab on the server already open)
    /// — a plain value read via `.onAppear` alone would leak a stale tab
    /// onto the next *different* server selected without the palette.
    @Binding var pendingSection: ServerSection?
    /// Fired when the Settings tab's "Remove Server" completes, so
    /// whoever owns `selectedServer` can clear it — this shell has no
    /// business knowing what "deselect" means at the sidebar level.
    var onServerRemoved: () -> Void = {}
    @Environment(ProcessManager.self) private var processes
    @State private var selectedSection: ServerSection = .console
    /// Set by the Console tab's crash-banner "Find X" action, consumed by
    /// `AddonsView` as its initial search — the one piece of cross-tab
    /// state this shell owns, since it's the one thing that owns tab
    /// switching in the first place.
    @State private var addonsQuery: String?
    /// Set when `start()` throws a folder-share lease conflict, so the
    /// header can offer "Start Anyway" — same recovery path as
    /// `start_inner`'s own `force` retry.
    @State private var leaseConflict: String?
    @State private var showingDuplicate = false
    @State private var showingChangeVersion = false
    @Environment(\.modelContext) private var modelContext
    /// The content pane's width, which decides what fits (`ServerPage.layout`).
    @State private var paneWidth: CGFloat

    init(server: ServerRecord, pendingSection: Binding<ServerSection?>, onServerRemoved: @escaping () -> Void = {}, width: CGFloat = 900) {
        self.server = server
        _pendingSection = pendingSection
        self.onServerRemoved = onServerRemoved
        _paneWidth = State(initialValue: width)
    }

    private var layout: ServerPage.Layout { ServerPage.layout(width: paneWidth, running: runtime.isRunning) }

    private var runtime: ServerRuntime { processes.runtime(for: server.id) }
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 0) {
            header
            JavaFixBanner(server: server)
            Divider().overlay(CPColor.line)
            HStack(spacing: 0) {
                sideRail
                Divider().overlay(CPColor.line)
                // The movement lives inside a fixed-size container so a leaving page can never hold layout space beside the rail.
                ZStack {
                    content
                        .id(selectedSection)
                        .transition(.cpPage(still: still))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .animation(CPMotion.hover, value: selectedSection)
                if layout.players {
                    Divider().overlay(CPColor.line)
                    playersRail
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { paneWidth = $0 }
        .onAppear {
            if let pendingSection { selectedSection = pendingSection; self.pendingSection = nil }
            AppRouter.shared.currentSection = selectedSection.rawValue
        }
        .onChange(of: selectedSection) { _, new in AppRouter.shared.currentSection = new.rawValue }
        .onDisappear { AppRouter.shared.currentSection = nil }
        // Also handles the same-server case (the command palette can send
        // you to a different tab on the server you're already viewing,
        // where `.onAppear` alone wouldn't fire again).
        .onChange(of: runtime.snapshot.status) { _, status in manageTunnel(status) }
        .onAppear { manageTunnel(runtime.snapshot.status) }
        // An answer given meanwhile (at launch, or in the Settings window) counts for the server on screen too.
        .onChange(of: TunnelPermission.shared.state) { manageTunnel(runtime.snapshot.status) }
        .onChange(of: TunnelPermission.shared.onceForAll) { manageTunnel(runtime.snapshot.status) }
        .onChange(of: pendingSection) { _, new in
            if let new { selectedSection = new; pendingSection = nil }
        }
        .sheet(isPresented: $showingDuplicate) {
            DuplicateServerSheet(server: server) { newRecord in
                modelContext.insert(newRecord)
            }
        }
        .sheet(isPresented: $showingChangeVersion) { ChangeVersionSheet(server: server) }
    }

    // MARK: - Actions menu

    private var actionsMenu: some View {
        CPMenuButton(help: "More actions", radius: 22, alignRight: true) {
            let running = runtime.isRunning
            return [
                CPMenuItem(title: "Copy invite", icon: "send") {
                    copyToPasteboard(LaunchInfo.inviteText(name: server.name, address: serverAddress, version: server.mcVersion), what: "Invite")
                },
                CPMenuItem(title: "Restart server", icon: "rotate", disabled: !running) { Task { await restartServer() } },
                CPMenuItem(title: "Change version or loader…", icon: "layers", disabled: running || server.serverType.isBedrock) { showingChangeVersion = true },
                CPMenuItem(title: "Duplicate server…", icon: "copy", disabled: running) { showingDuplicate = true },
                .line,
                CPMenuItem(title: "Force kill", icon: "power", danger: true, disabled: !running) { try? runtime.forceKill() },
            ]
        } label: {
            Image(icon: "more-horizontal")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(CPColor.inkDim)
                .frame(width: 44, height: 44)
                .background(CPColor.surface3, in: Circle())
                .overlay(Circle().strokeBorder(CPColor.line))
        }
    }

    private func restartServer() async {
        guard runtime.isRunning else { return }
        try? runtime.stop()
        for _ in 0..<120 {
            try? await Task.sleep(for: .milliseconds(500))
            if !runtime.isRunning { break }
        }
        startServer(force: false)
    }

    // MARK: - Players rail

    /// Who is on the server right now, and a one-click invite.
    private var playersRail: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Online").font(CPFont.text(11, weight: .medium)).foregroundStyle(CPColor.inkFaint)
                Spacer()
                Text("\(runtime.online.count)").font(CPFont.text(12, weight: .semibold)).monospacedDigit().foregroundStyle(CPColor.inkDim)
            }
            if runtime.online.isEmpty {
                Text("No one online yet. Send them an invite.").font(CPFont.text(12)).foregroundStyle(CPColor.inkFaint)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(runtime.online.enumerated()), id: \.element) { i, name in
                            let c = CPCorners.column(i, of: runtime.online.count, chosen: nil, pill: 0)
                            HStack(spacing: 8) {
                                PlayerAvatar(name: name, size: 20)
                                Text(name).font(CPFont.text(13)).foregroundStyle(CPColor.ink).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10).frame(height: 40)
                            .background(CPColor.surface2, in: UnevenRoundedRectangle(cornerRadii: .init(top: c.top, bottom: c.bottom), style: .circular))
                        }
                    }
                }
            }
            Button {
                copyToPasteboard(LaunchInfo.inviteText(name: server.name, address: serverAddress, version: server.mcVersion), what: "Invite")
            } label: {
                Label("Invite", icon: "send")
            }
            .cpButton(size: .sm, block: true)
        }
        .padding(14)
        .frame(width: ServerPage.players)
    }

    // MARK: - Header

    /// Your own computer: what Join uses, whatever the shared address is.
    private var localAddress: String {
        LaunchInfo.address(lanIP: nil, port: GameServers.port(dir: URL(fileURLWithPath: server.path), type: server.serverType))
    }

    /// What friends use (pill, Copy, Invite): saved permanent address, else the automatic tunnel, else home network.
    private var serverAddress: String {
        let lan = LaunchInfo.address(lanIP: NetworkInfo.lanIP(), port: GameServers.port(dir: URL(fileURLWithPath: server.path), type: server.serverType))
        return LaunchInfo.bestAddress(manual: server.manualTunnelAddress, tunnel: PlayitAgent.shared.address(forPort: Int(NetworkInfo.port(serverDir: URL(fileURLWithPath: server.path)))) ?? TunnelManager.shared.status(server.id).address, lan: lan)
    }

    /// The address friends outside the home network use, when there is one (a saved permanent address or a tunnel).
    private var publicAddress: String? {
        let port = Int(NetworkInfo.port(serverDir: URL(fileURLWithPath: server.path)))
        let found = server.manualTunnelAddress ?? PlayitAgent.shared.address(forPort: port) ?? TunnelManager.shared.status(server.id).address
        return found?.trimmingCharacters(in: .whitespaces).isEmpty == false ? found : nil
    }

    /// Opens the free tunnel once the server is up, if that is allowed; the first time it asks. Java only (the tunnel
    /// carries TCP). `ServerRuntime` closes it when the server stops, whatever page is open.
    private func manageTunnel(_ status: ServerStatus) {
        guard status == .running, !server.serverType.isBedrock, !PlayitSettings.isEnabled(server.id),
              !TunnelManager.shared.status(server.id).running else { return }
        let id = server.id, port = NetworkInfo.port(serverDir: URL(fileURLWithPath: server.path))
        TunnelPermission.shared.serverRunning(id, name: server.name) {
            Task { await TunnelManager.shared.start(serverID: id, port: port) }
        }
    }

    private func copyToPasteboard(_ text: String, what: String = "Address") {
        Toasts.shared.copy(text, what: what, detail: what == "Invite" ? "Paste it to your friends" : "")
    }

    private var header: some View {
        let narrow = paneWidth < 700
        let status = runtime.snapshot.status
        let steps = LaunchInfo.steps(for: status)
        return HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(server.name)
                    .font(CPFont.display(narrow ? 24 : 32, weight: .semibold))
                    .tracking(narrow ? -0.72 : -0.96)
                    .foregroundStyle(CPColor.ink)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    StatePill(status: status)
                    Badge(text: server.serverType.label, tone: .accent)
                    if let v = server.mcVersion { Badge(text: "MC \(v)", tone: .neutral) }
                    if runtime.snapshot.reattached { Badge(text: "Reattached", tone: .neutral, symbol: "link") }
                    if runtime.isRunning {
                        Text(runtime.online.isEmpty ? "No one online" : "\(runtime.online.count) online")
                            .font(CPFont.text(12)).foregroundStyle(CPColor.inkFaint).lineLimit(1).padding(.leading, 4)
                    }
                }
                if runtime.isRunning {
                    HStack(spacing: 8) {
                        Button { copyToPasteboard(serverAddress) } label: {
                            HStack(spacing: 8) {
                                Text(serverAddress).font(.system(size: 12, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                                Image(icon: "copy").font(.system(size: 12))
                            }
                        }
                        .cpButton(size: .sm).help("Copy the address")
                        Button("Play") { play() }.cpButton(size: .sm)
                    }
                }
                if status == .starting {
                    HStack(spacing: 16) {
                        ForEach(steps.indices, id: \.self) { i in
                            HStack(spacing: 6) {
                                Text(steps[i].done ? "✓" : steps[i].active ? "•" : "").frame(width: 10)
                                Text(steps[i].label)
                            }
                            .font(CPFont.text(11)).foregroundStyle(CPColor.inkFaint)
                            .opacity(steps[i].done || steps[i].active ? 1 : 0.5)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                powerButton
                actionsMenu
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 14)
        .cpConfirm($leaseConflict, icon: "alert", title: { _ in "\(server.name) is in use on another computer" }, message: { $0 },
                   verb: "Start anyway", danger: true) { _ in startServer(force: true) }
    }

    private var powerButton: some View {
        let power = ServerPage.power(runtime.snapshot.status)
        return Button {
            if power.primary { startServer(force: false) } else { try? runtime.stop() }
        } label: {
            HStack(spacing: 8) {
                if let icon = power.icon { Image(icon: icon) }
                Text(power.word)
            }
            .frame(minWidth: 72)      // with the padding, the button is at least 112 wide
        }
        .cpButton(power.primary ? .primary : .secondary, size: .lg, busy: power.busy)
    }

    private func play() {
        Task {
            // Java servers go through OMNI Launcher; it is downloaded first when it isn't installed.
            if !server.serverType.isBedrock, !(server.mcVersion ?? "").isEmpty { _ = await UpdateFlow.shared.ensureLauncher() }
            if !server.serverType.isBedrock, OMNILauncherLink.canPlay(minecraft: server.mcVersion),
               OMNILauncherLink.play(name: server.name, address: localAddress, publicAddress: publicAddress, minecraft: server.mcVersion ?? "") {
                return
            }
            let plan = JoinLink.plan(isBedrock: server.serverType.isBedrock, name: server.name, address: localAddress)
            if !plan.bedrock { copyToPasteboard(plan.address); Toasts.shared.show("Open Minecraft and join", detail: "Paste the address under Multiplayer", symbol: "play") }
            _ = JoinLink.open(plan)
        }
    }

    // MARK: - Pages

    private var sideRail: some View {
        let sections = ServerSection.allCases.filter { $0.applies(to: server.serverType) }
        let chosen = sections.firstIndex(of: selectedSection)
        let names = layout.railNames
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: CPSidebar.gap) {
                ForEach(Array(sections.enumerated()), id: \.element) { i, section in
                    PageRow(label: section.label, symbol: section.symbol, on: selectedSection == section, names: names,
                            corners: CPCorners.column(i, of: sections.count, chosen: chosen, pill: 20)) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { selectedSection = section }
                    }
                }
            }
            .padding(8)
        }
        .frame(width: names ? ServerPage.railWide : ServerPage.railNarrow)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch selectedSection {
        case .performance:
            PerformanceView(server: server, runtime: runtime)
        case .console:
            ConsoleView(record: server, runtime: runtime, onFindDependency: { modID in
                addonsQuery = modID
                selectedSection = .addons
            })
        case .chat:
            ChatView(server: server, runtime: runtime)
        case .map:
            MapView(server: server, runtime: runtime)
        case .network:
            NetworkView(server: server)
        case .players:
            PlayersView(record: server)
        case .settings:
            SettingsView(server: server, onRemoved: onServerRemoved)
        case .backups:
            BackupsView(server: server)
        case .addons:
            AddonsView(server: server, initialQuery: addonsQuery)
        case .mods:
            ModsView(server: server)
        case .worlds:
            WorldsView(server: server)
        case .files:
            FilesView(server: server)
        case .resourcepacks:
            BedrockResourcePacksView(server: server)
        }
    }

    // MARK: - Actions

    private func startServer(force: Bool) {
        do {
            try runtime.start(record: server, force: force)
            Toasts.shared.show("Starting \(server.name)", symbol: "play")
        } catch RconServiceError.message(let message) where message.hasPrefix("In use on") {
            leaseConflict = message
        } catch {
            runtime.push(.system, error.localizedDescription)
            Toasts.shared.error("Couldn't start \(server.name)", detail: error.localizedDescription)
        }
    }
}

/// Small pill — direct visual port of `ui.tsx`'s `Badge`.
struct Badge: View {
    let text: String
    var tone: Tone = .neutral
    var symbol: String?

    enum Tone { case accent, neutral, ok, warn, bad, info }

    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(icon: symbol).font(.system(size: 9)) }
            Text(text)
        }
        .font(CPFont.text(10, weight: .medium))
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(bg, in: CPPill)
        .overlay(CPPill.strokeBorder(CPColor.line, lineWidth: 1))
        .foregroundStyle(fg)
        .fixedSize()
    }

    private var bg: Color {
        switch tone {
        case .accent: CPColor.accentMuted.opacity(0.6)
        case .neutral: Color.clear
        case .ok: CPColor.ok.opacity(0.08)
        case .warn: CPColor.warn.opacity(0.08)
        case .bad: CPColor.bad.opacity(0.08)
        case .info: CPColor.info.opacity(0.08)
        }
    }

    private var fg: Color {
        switch tone {
        case .accent: CPColor.accentSoft
        case .neutral: CPColor.inkFaint
        case .ok: CPColor.okSoft
        case .warn: CPColor.warnSoft
        case .bad: CPColor.badSoft
        case .info: CPColor.infoSoft
        }
    }
}
