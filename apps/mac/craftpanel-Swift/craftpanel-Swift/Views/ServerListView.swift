import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// The sections in column 2. Batches B–H each fill in one of the
/// `.comingSoon` cases with a real view — the case exists now so the
/// navigation shape is right from the start rather than being rebuilt
/// later.
enum ServerSection: String, CaseIterable, Identifiable, Hashable {
    case performance, console, chat, network, players, map, settings, addons, mods, worlds, backups, files, resourcepacks

    var id: String { rawValue }

    var label: String {
        switch self {
        case .performance: "Performance"
        case .console: "Console"
        case .chat: "Chat"
        case .map: "Map"
        case .network: "Network"
        case .players: "Players"
        case .settings: "Settings"
        case .addons: "Add-ons"
        case .mods: "Mods"
        case .worlds: "Worlds"
        case .backups: "Backups"
        case .files: "Files"
        case .resourcepacks: "Resource Packs"
        }
    }

    /// SF Symbols throughout — no hand-drawn SVG icon set to maintain.
    var symbol: String {
        switch self {
        case .performance: "activity"
        case .console: "terminal"
        case .chat: "message-circle"
        case .map: "map"
        case .network: "signal"
        case .players: "users"
        case .settings: "sliders"
        case .addons: "sparkle"
        case .mods: "package"
        case .worlds: "globe"
        case .backups: "archive"
        case .files: "folder"
        case .resourcepacks: "image"
        }
    }

    /// Bedrock has no RCON, no Modrinth ecosystem and a different world
    /// format — same gating the Tauri app applies via `hasNoRcon`. Mods
    /// only shows for loaders that actually load from a `mods/` folder
    /// (Fabric/Forge — Paper/Spigot use plugins instead), matching the
    /// Tauri sidebar's own conditional `hasMods` tab. Resource Packs is
    /// the mirror image of Add-ons: Bedrock's own folder-based pack
    /// system (`BedrockResourcePackManager`), so it only shows there —
    /// Java servers already get resource-pack management inside Add-ons.
    func applies(to type: ServerType) -> Bool {
        if self == .mods { return ModsManager.loaderUsesMods(type) }
        if self == .resourcepacks { return type.isBedrock }
        guard type.isBedrock else { return true }
        return switch self {
        case .players, .addons, .worlds, .chat, .map: false
        default: true
        }
    }
}

/// 2-pane shell: a server-list sidebar + one content pane that owns its
/// own tab bar (`ServerDetailShell`) — the actual Tauri shape (sidebar +
/// `<main>` with an internal `<Tabs>` row), not a 3-column app.
struct ServerListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ProcessManager.self) private var processes
    @Query(sort: \ServerRecord.createdAt) private var servers: [ServerRecord]

    /// What the content pane shows.
    private enum Place: Equatable { case overview, settings, server(ServerRecord) }
    @State private var place = Place.overview
    @Bindable private var router = AppRouter.shared
    @Bindable private var actions = ServerActions.shared
    @State private var permission = TunnelPermission.shared
    @State private var pendingFolder: URL?
    @State private var transferTarget: ServerRecord?
    @State private var removing: ServerRecord?
    @State private var dropTargeted = false
    @AppStorage("cp.sidebarCollapsed") private var collapsed = false
    @Environment(\.accessibilityReduceMotion) private var still
    /// Which page the content pane is on, for the move from one to the next.
    private var placeKey: String {
        switch place {
        case .overview: "overview"
        case .settings: "settings"
        case .server(let server): "server-\(server.id)"
        }
    }
    /// The tab to open next, consumed once by `ServerDetailShell`.
    @State private var pendingSection: ServerSection?

    private var chosen: ServerRecord? { if case .server(let s) = place { s } else { nil } }

    private func open(_ server: ServerRecord, _ section: ServerSection? = nil) {
        pendingSection = section
        place = .server(server)
    }

    private func add(_ server: ServerRecord) {
        modelContext.insert(server)
        open(server)
    }

    var body: some View {
        // A plain two-pane layout (not NavigationSplitView) so macOS doesn't add its own sidebar button.
        HStack(spacing: CPPane.gap) {
            serverColumn.cpPane(.sidebar)
            VStack(spacing: 0) {
                // Checks on launch, like a game launcher — silent unless there's actually something newer.
                UpdateBanner()
                // A new page fades and rises into place. The old one goes at once, so the two never share the pane.
                ZStack {
                    detailColumn.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .id(placeKey)
                        .transition(.cpPage(still: still))
                }
                .animation(CPMotion.hover, value: placeKey)
            }
            .overlay(alignment: .bottom) { ToastOverlay() }
            .cpPane(.content)
        }
        // On the whole row of panes, so the page beside the sidebar moves with it.
        .animation(still ? nil : CPMotion.hover, value: collapsed)
        // The panes start under the title bar: the window buttons are macOS's own, where every other window has them.
        .padding([.horizontal, .bottom], CPPane.inset)
        .task {
            // Re-adopt any server whose session file says it's still
            // alive from before this launch — runs once, since `.task`
            // is keyed to this view's identity and this is the root view.
            processes.adoptAll(records: servers)
            if !AppDefaults.helpTourSeen {
                router.helpContext = "tour"
                router.showHelp = true
            }
            // Before any server needs it, so a schedule or a crash restart never has to wait for an answer.
            guard !isRunningUnitTests, servers.contains(where: { !$0.serverType.isBedrock && !PlayitSettings.isEnabled($0.id) }) else { return }
            try? await Task.sleep(for: .seconds(1))   // the tour, or a wizard, goes first
            permission.appOpened()
        }
        .sheet(isPresented: $router.showHelp) { HelpView(context: router.helpContext) }
        .sheet(item: Binding(get: { permission.question }, set: { _ in })) { q in
            TunnelQuestionView(question: q) { permission.answer($0) }
        }
        // A question that waited behind another window can be asked now.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEndSheetNotification)) { _ in
            Task { try? await Task.sleep(for: .milliseconds(400)); permission.windowClosed() }
        }
        .onChange(of: router.destination) { _, dest in
            guard let dest else { return }
            router.destination = nil
            switch dest {
            case .overview: place = .overview
            case .settings: place = .settings
            case .server(let id, let section):
                if let s = servers.first(where: { $0.id == id }) { open(s, section) }
            }
        }
        .onChange(of: place) { router.selectedServerID = chosen?.id }
        // Drop a server folder anywhere on the window to add it.
        .onDrop(of: [UTType.fileURL], isTargeted: $dropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in
                    var isDir: ObjCBool = false
                    if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                        pendingFolder = url
                    } else {
                        Toasts.shared.show("Drop a folder", detail: "Drag the server's folder here, not a file", symbol: "folder")
                    }
                }
            }
            return true
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(CPColor.accent, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .background(CPColor.solid.opacity(0.92), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay { Label("Drop a server folder to add it", icon: "folder-open").font(CPFont.text(15, weight: .medium)) }
                    .padding(8).allowsHitTesting(false)
            }
        }
        .fileImporter(isPresented: $router.showAddFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { pendingFolder = url }
        }
        .sheet(item: $pendingFolder) { folder in
            AddServerSheet(folder: folder) { add($0) }
        }
        .sheet(item: $transferTarget) { target in
            TransferToOmniHostSheet(server: target) { open($0) }
        }
        .cpConfirm($removing, icon: "trash", title: { "Remove \($0.name)?" },
                   message: { _ in "The server disappears from OMNIServers but its folder and world stay exactly where they are. You can add it again any time." },
                   verb: "Remove", danger: true) { server in
            if chosen?.id == server.id { place = .overview }
            modelContext.delete(server)
        }
        .cpConfirm($actions.conflict, icon: "alert", title: { "\($0.server.name) is in use on another computer" },
                   message: { "\($0.message)\n\nRunning it on two computers at once can damage the world." },
                   verb: "Start anyway", danger: true) { actions.start($0.server, in: processes, force: true) }
        .sheet(item: $router.creating) { start in
            CreateServerWizard(start) { add($0) }
        }
        .background {
            // A hidden, always-present button is the standard SwiftUI way
            // to attach a window-level keyboard shortcut that isn't tied
            // to a menu-bar item — works regardless of which control has
            // focus, same as a real ⌘K palette anywhere else on macOS.
            Button("") { router.showPalette = true }
                .keyboardShortcut("k", modifiers: .command)
                .hidden()
        }
        .sheet(isPresented: $router.showPalette) {
            CommandPalette(
                servers: servers,
                onGoToServer: { open($0, $1) },
                onOpenOverview: { place = .overview },
                onOpenSettings: { place = .settings },
                onAddFolder: { router.showAddFolder = true },
                onDismiss: { router.showPalette = false }
            )
            .environment(processes)
        }
    }

    private func openLauncher() {
        Task { await UpdateFlow.shared.openLauncher() }
    }

    private func openHelp() {
        router.helpContext = HelpContext.topic(settings: place == .settings, overview: place == .overview, section: router.currentSection)
        router.showHelp = true
    }

    private func openReport() {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        if let url = IssueLink.url(version: v, log: IssueLink.logTail(serverPath: chosen?.path)) { NSWorkspace.shared.open(url) }
    }

    // MARK: The sidebar

    /// Full list, or a slim strip of icons (the button at the top changes it).
    private var serverColumn: some View {
        // One container that stays and changes width. A `Group` would hand the frame to whichever column is showing,
        // so pressing the button replaced it instead of resizing it. Each column keeps its own width inside, so its rows
        // don't reflow on the way.
        ZStack(alignment: .topLeading) {
            if collapsed { collapsedColumn.frame(width: CPSidebar.rail) }
            else { expandedColumn.frame(width: CPSidebar.wide) }
        }
        .frame(width: collapsed ? CPSidebar.rail : CPSidebar.wide, alignment: .topLeading)
        // Drawn once, over both widths, so it never moves when it is pressed. Both columns leave its place free.
        .overlay(alignment: .topLeading) {
            collapseButton.padding(.leading, CPSidebar.toggleLeading).padding(.top, CPSidebar.toggleTop)
        }
    }

    private var collapseButton: some View {
        Button { collapsed.toggle() } label: {
            Image(icon: "panel-left").font(.system(size: 14, weight: .medium)).foregroundStyle(CPColor.inkFaint)
                .frame(width: CPSidebar.toggle, height: CPSidebar.toggle).contentShape(Rectangle())
        }
        .cpTap(hoverScale: 1.1, shake: false)
        .iconHelp(collapsed ? "Show the full sidebar" : "Shrink the sidebar to icons")
    }

    /// The rows that are not servers, the same in both widths.
    private struct Entry { let icon: String, title: String, help: String, on: Bool, action: () -> Void }

    private var places: [Entry] {
        [Entry(icon: "gauge", title: "Overview", help: "All servers at a glance", on: place == .overview) { place = .overview },
         Entry(icon: "cube", title: "Play Minecraft", help: "Open OMNI Launcher", on: false, action: openLauncher)]
    }

    private var tools: [Entry] {
        [Entry(icon: "help", title: "Help & tutorials", help: "Search OMNIServers help and tutorials", on: false, action: openHelp),
         Entry(icon: "flag", title: "Report an issue", help: "Report a bug or send an idea. Opens a new issue on GitHub", on: false, action: openReport),
         Entry(icon: "gear", title: "Settings", help: "OMNIServers settings: Java, updates and more", on: place == .settings) { place = .settings }]
    }

    @ViewBuilder
    private func group(_ entries: [Entry]) -> some View {
        let on = entries.firstIndex(where: \.on)
        VStack(spacing: CPSidebar.gap) {
            ForEach(Array(entries.enumerated()), id: \.element.title) { i, e in
                let corners = CPCorners.column(i, of: entries.count, chosen: on, pill: CPSidebar.rowHeight / 2)
                if collapsed { RailTile(icon: e.icon, on: e.on, corners: corners, help: e.title == "Overview" ? e.title : e.title + ": " + e.help, action: e.action) }
                else { SidebarRow(icon: e.icon, title: e.title, on: e.on, corners: corners, help: e.help, action: e.action) }
            }
        }
    }

    private var serverRows: some View {
        let on = servers.firstIndex { $0.id == chosen?.id }
        return VStack(spacing: CPSidebar.gap) {
            ForEach(Array(servers.enumerated()), id: \.element.id) { i, server in
                LiveSidebarServer(server: server, runtime: processes.runtime(for: server.id), rail: collapsed, on: i == on,
                                  corners: CPCorners.column(i, of: servers.count, chosen: on, pill: CPSidebar.rowHeight / 2)) { open(server) }
                    .contextMenu { serverMenu(server) }
                    .transition(.opacity)
            }
        }
        // A server that is added or removed fades, and the others close up.
        .animation(still ? nil : CPMotion.hover, value: servers.map(\.id))
    }

    private func newServer() { router.creating = .own }

    private var collapsedColumn: some View {
        VStack(spacing: 14) {
            Color.clear.frame(width: CPSidebar.toggle, height: CPSidebar.toggle).padding(.top, CPSidebar.toggleTop)
            Button(action: newServer) { Image(icon: "plus").font(.system(size: 18, weight: .semibold)).frame(width: 52 - 2 * CPButtonSize.md.hPad) }
                .cpButton(.primary).iconHelp("New server")
            ScrollView {
                VStack(spacing: 14) {
                    group(places)
                    serverRows
                }
                .padding(.horizontal, 12).padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
            group(tools).padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
    }

    private var expandedColumn: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    // The sidebar button's place, level with the name.
                    Color.clear.frame(width: CPSidebar.toggle, height: CPSidebar.toggle)
                        .padding(.leading, CPSidebar.toggleLeading - CPSidebar.side)
                    Wordmark(size: 24)
                    Spacer(minLength: 0)
                    // Only the number fits beside the button, as in the Windows/Linux app.
                    if runningCount > 0 {
                        Text("\(runningCount)").font(CPFont.text(11.5, weight: .semibold)).monospacedDigit().foregroundStyle(CPColor.okSoft)
                            .padding(.horizontal, 8).frame(height: 20)
                            .background(CPTone.ok.bg, in: CPPill).overlay(CPPill.strokeBorder(CPTone.ok.line, lineWidth: 1))
                            .iconHelp("\(runningCount) running")
                    }
                }
                // Two joined buttons: the big one creates, the small one opens the other ways to start.
                HStack(spacing: 2) {
                    NewServerPart(left: true, action: newServer) {
                        Label("New server", icon: "plus").font(CPFont.text(14, weight: .bold))
                    }
                    CPMenuButton(help: "More ways to add a server", corners: .init(left: 6, right: 20), alignRight: true) {
                        [CPMenuItem(title: "Quick start: Skyblock, Bedwars, Survival…", icon: "zap") { router.creating = .gameMode },
                         CPMenuItem(title: "Browse modpacks…", icon: "package") { router.creating = .modpack },
                         CPMenuItem(title: "Add an existing folder…", icon: "folder-open") { router.showAddFolder = true }]
                    } label: {
                        NewServerPart.face(left: false) { Image(icon: "chevron-down").font(.system(size: 16, weight: .semibold)) }
                    }
                }
            }
            .padding(.horizontal, CPSidebar.side).padding(.top, CPSidebar.toggleTop).padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    group(places)
                    Text("Your servers").font(CPFont.text(11, weight: .medium)).foregroundStyle(CPColor.inkFaint)
                        .padding(.leading, CPSidebar.side).padding(.top, 16).padding(.bottom, 8)
                    if servers.isEmpty { CPEmptyState(icon: "server", title: "No servers yet", compact: true) } else { serverRows }
                }
                .padding(.horizontal, CPSidebar.side).padding(.vertical, 4)
            }
            group(tools).padding(CPSidebar.side)
        }
    }

    @ViewBuilder
    private func serverMenu(_ server: ServerRecord) -> some View {
        let running = processes.isRunning(server.id)
        if running {
            Button("Stop") { actions.stop(server, in: processes) }.disabled(processes.runtime(for: server.id).snapshot.status == .stopping)
        } else {
            Button("Start") { actions.start(server, in: processes) }
        }
        Button("Open") { open(server) }
        if OmniHostTransfer.canTransfer(server.serverType) {
            Button("Move to OMNIHost…") { transferTarget = server }
        }
        Divider()
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: server.path)]) }
        Button("Copy folder path") { Toasts.shared.copy(server.path, what: "Path") }
        Divider()
        Button("Remove from OMNIServers…", role: .destructive) { removing = server }.disabled(running)
    }

    private var runningCount: Int {
        servers.count { processes.isRunning($0.id) }
    }

    // MARK: The content pane

    @ViewBuilder
    private var detailColumn: some View {
        switch place {
        case .settings: AppSettingsView()
        case .overview: OverviewView(servers: servers, onCreated: { add($0) }) { open($0, $1) }
        case .server(let server):
            // `.id` gives each server a fresh page: otherwise the next one would open on the tab of the last one.
            ServerDetailShell(server: server, pendingSection: $pendingSection, onServerRemoved: { place = .overview }).id(server.id)
        }
    }
}

/// A server in the list with its live values.
private struct LiveSidebarServer: View {
    let server: ServerRecord
    let runtime: ServerRuntime
    let rail: Bool
    let on: Bool
    let corners: (top: CGFloat, bottom: CGFloat)
    let action: () -> Void
    @State private var limits = ServerLimits()

    var body: some View {
        let facts = ServerFacts.of(server, runtime, limits: limits)
        Group {
            if rail { RailTile(server: facts, on: on, corners: corners, action: action) }
            else { SidebarServerRow(facts: facts, on: on, corners: corners, action: action) }
        }
        .task(id: runtime.snapshot.status) { limits = .read(server.path, server.serverType) }
    }
}

// `.fileImporter`'s callback URL needs to conform to `Identifiable` for
// `.sheet(item:)` to key off it directly — URL doesn't by default.
extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

/// One half of the joined "New server" button: round on the outside, small corners where the halves meet.
private struct NewServerPart<L: View>: View {
    let left: Bool
    let action: () -> Void
    @ViewBuilder var label: () -> L

    var body: some View {
        Button(action: action) { Self.face(left: left, content: label) }.cpPlain(corners: .init(left: left ? 20 : 6, right: left ? 6 : 20))
    }

    static func face(left: Bool, @ViewBuilder content: () -> L) -> some View { NewServerFace(left: left, content: content()) }
}

private struct NewServerFace<L: View>: View {
    let left: Bool
    let content: L
    @State private var hovering = false

    var body: some View {
        let shape = UnevenRoundedRectangle(cornerRadii: .init(left: left ? 20 : 6, right: left ? 6 : 20), style: .circular)
        content
            .foregroundStyle(CPColor.onAccent)
            .frame(maxWidth: left ? .infinity : nil).frame(width: left ? nil : 42, height: CPControl.height)
            .background(hovering ? CPColor.accentHover : CPColor.accent, in: shape)
            .contentShape(shape)
            .onHover { hovering = $0 }
            .animation(CPMotion.hover, value: hovering)
    }
}

#Preview {
    ServerListView()
        .modelContainer(for: ServerRecord.self, inMemory: true)
        .environment(ProcessManager())
}
