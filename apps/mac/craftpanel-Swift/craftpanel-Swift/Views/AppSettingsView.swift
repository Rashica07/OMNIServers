import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers

/// OMNIServers's own settings — native port of `SettingsPage.tsx`: header,
/// underline tabs (General · Account · Updates · Java · Backups ·
/// Diagnostics · About), a centered 672 pt column of cards. Every control
/// saves immediately (native convention; the web page had a Save button —
/// listed as an intentional deviation in docs/ui-inventory.md).
///
/// Shown both in the main window (sidebar → "OMNIServers settings", like
/// Tauri) and in the standard macOS Settings window (⌘,).
struct AppSettingsView: View {
    enum Tab: String, CaseIterable, Hashable {
        case general, privacy, account, updates, java, backups, diagnostics, about
        var label: String { rawValue.capitalized }
        var symbol: String {
            switch self {
            case .general: "sliders"
            case .privacy: "shield"
            case .account: "user"
            case .updates: "download"
            case .java: "cpu"
            case .backups: "archive"
            case .diagnostics: "activity"
            case .about: "info"
            }
        }
    }

    @State var tab: Tab = .general
    var showsHeader = true
    @State private var width: CGFloat = 0
    /// The same rule as beside a server's page: names while the page itself keeps enough room.
    private var names: Bool { width == 0 || ServerPage.layout(width: width, running: false).railNames }

    var body: some View {
        VStack(spacing: 0) {
            if showsHeader {
                Text("OMNIServers settings")
                    .font(CPFont.section())
                    .foregroundStyle(CPColor.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 12)
                    .overlay(alignment: .bottom) { Rectangle().fill(CPColor.line).frame(height: 1) }
            }
            HStack(spacing: 0) {
                VStack(spacing: 3) {
                    ForEach(Array(Tab.allCases.enumerated()), id: \.element) { i, t in
                        PageRow(label: t.label, symbol: t.symbol, on: tab == t, names: names,
                                corners: CPCorners.column(i, of: Tab.allCases.count, chosen: Tab.allCases.firstIndex(of: tab), pill: 20)) {
                            withAnimation(CPMotion.hover) { tab = t }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(8)
                .frame(width: names ? ServerPage.railWide : ServerPage.railNarrow)
                Divider().overlay(CPColor.line)

                CPPage {
                    switch tab {
                    case .general: GeneralSettings()
                    case .privacy: PrivacySettings()
                    case .account: AccountSettings()
                    case .updates: UpdateSettings()
                    case .java: JavaSettings()
                    case .backups: BackupSettings()
                    case .diagnostics: DiagnosticsSettings()
                    case .about: AboutSettings()
                    }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

// MARK: - General

private struct GeneralSettings: View {
    private let store = ThemeStore.shared
    @State private var ram = Double(AppDefaults.defaultRAMMB)
    @State private var java = AppDefaults.defaultJavaPath
    @State private var keepOnQuit = AppDefaults.keepServersOnQuit
    @State private var stayAwake = AppDefaults.stayAwakeOnPower
    @State private var lidClosed = false
    @State private var grant: PageGrant?
    @State private var lidBusy = false
    @State private var expert = AppDefaults.expertMode
    @State private var lightMode = AppDefaults.lightMode

    private func setLidClosed(_ on: Bool) {
        lidBusy = true
        Task {
            _ = await LidSleep.set(disable: on)
            lidClosed = LidSleep.isDisabled()
            lidBusy = false
        }
    }

    var body: some View {
        SettingsCard(title: "Look", symbol: "palette", description: "Dark or light, and the colour of the main buttons.") {
            HStack(spacing: 10) {
                ForEach(CPThemeID.allCases) { t in
                    ThemeSwatch(theme: t, selected: store.theme == t) { store.set(t) }
                }
            }
            Text("Accent").font(CPFont.caption(.medium)).foregroundStyle(CPColor.inkDim).padding(.top, 14)
            HStack(spacing: 8) {
                ForEach(CPAccentID.allCases) { a in
                    AccentSwatch(accent: a, selected: store.accent == a) { store.set(a) }
                }
            }
        }

        SettingsCard(title: "Defaults for new servers", symbol: "sliders") {
            CPField(label: "Default Java", hint: "used for new servers — `java` = whatever's on PATH") {
                TextField(cp: "java", text: $java)
                    .textFieldStyle(.cp)
                    .font(CPFont.mono())
                    .onChange(of: java) { _, v in AppDefaults.defaultJavaPath = v.isEmpty ? "java" : v }
            }
            CPField(label: "Default memory for new servers") {
                HStack {
                    CPSlider(value: $ram, range: 1024...Double(max(4096, SystemRAM.totalMB)), step: 512,
                             label: "Default memory", format: { SystemRAM.format(mb: Int($0)) })
                        .onChange(of: ram) { _, v in AppDefaults.defaultRAMMB = UInt32(v) }
                    Text(SystemRAM.format(mb: Int(ram)))
                        .font(CPFont.mono(13))
                        .frame(width: 64, alignment: .trailing)
                }
            }
            .padding(.top, 12)
            CPSwitchRow(title: "Keep servers running when I quit OMNIServers",
                         hint: "Quitting won't stop your servers — the app re-adopts them next launch. (Closing the window already keeps them; this covers Quit.)", isOn: $keepOnQuit)
                .onChange(of: keepOnQuit) { _, v in AppDefaults.keepServersOnQuit = v }
            .padding(.top, 16)
            CPSwitchRow(title: "Stay awake on power",
                        hint: "Stops this Mac from sleeping while it's plugged in — on battery it still sleeps normally. What lets a server's scheduled start actually fire instead of sitting there asleep.",
                        isOn: $stayAwake)
                .onChange(of: stayAwake) { _, v in
                    AppDefaults.stayAwakeOnPower = v
                    PowerKeeper.shared.setEnabled(v)
                }
            .padding(.top, 12)
            CPSwitchRow(title: "Keep running with the lid closed",
                        hint: "Laptops sleep when you close the lid, which stops the server. This turns that off until you switch it back, and asks for your Mac password. Keep it plugged in and somewhere it can breathe.",
                        isOn: Binding(get: { lidClosed }, set: { v in
                            guard !lidBusy else { return }
                            if v { grant = PagePermission.shared.request(.lidClosed) { setLidClosed(true) } }
                            else { PagePermission.shared.allow(.lidClosed); setLidClosed(false) }
                        }))
                .disabled(lidBusy)
            .padding(.top, 12)
            .task {
                lidClosed = LidSleep.isDisabled()
                if lidClosed { PagePermission.shared.allow(.lidClosed) }
            }
            .cpGrant($grant)
            CPSwitchRow(title: "Expert mode", hint: "Shows the raw server.properties editor and other power tools.", isOn: $expert)
                .onChange(of: expert) { _, v in AppDefaults.expertMode = v }
            .padding(.top, 12)
        }

        SettingsCard(title: "Light mode", symbol: "gauge",
                     description: "OMNIServers turns this on by default on Macs with under 8 GB of memory or fewer than 4 cores. It reduces animation and keeps a shorter console history to leave more room for the game.") {
            CPSwitchRow(title: "Use Light mode", hint: "This changes OMNIServers's effects and console history; it does not change Minecraft settings.", isOn: $lightMode)
                .onChange(of: lightMode) { _, value in AppDefaults.lightMode = value; ThemeStore.shared.refreshGlass() }
            let system = SystemMemory.current()
            Text("This Mac: \(SystemRAM.format(mb: system.totalMB)), \(system.cores) cores · \(lightMode ? "Light mode on" : "Light mode off")")
                .font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
        }

        PlayerNoticeSettings()
    }
}

/// The answer to "open this server to the internet?", and the way back from it.
struct InternetSettings: View {
    @State private var permission = TunnelPermission.shared

    var body: some View {
        SettingsCard(title: "Opening servers to the internet", symbol: "globe",
                     description: "A free tunnel through bore.pub gives a Java server an address that works from anywhere.") {
            CPSwitchRow(title: "Open a free join link automatically", hint: permission.status, divider: false,
                        isOn: Binding(get: { permission.state.opensByItself }, set: { permission.setAutomatic($0) }))
            Text("The address is used for the address chip and Invite. On this Mac you still join with localhost, and a permanent address saved in Network wins.")
                .font(CPFont.caption()).foregroundStyle(CPColor.inkFaint).fixedSize(horizontal: false, vertical: true)
            if permission.hasAnswer {
                Button("Ask me again") { permission.forget() }.cpButton(size: .sm)
            }
        }
    }
}

/// Join/leave notices and your in-game chat name.
private struct PlayerNoticeSettings: View {
    @AppStorage("cp.notifyJoins") private var joins = true
    @AppStorage("cp.notifyChat") private var chat = false
    @AppStorage("cp.chatName") private var chatName = "Host"

    var body: some View {
        SettingsCard(title: "Players & chat", symbol: "message-circle") {
            CPSwitchRow(title: "Tell me when players join or leave",
                         hint: "A macOS notification when OMNIServers is in the background, a small pop-up when you're in the app. Advancements too. The Dock icon shows how many are online.", isOn: $joins)
            CPSwitchRow(title: "Also notify for every chat message", hint: "Can get noisy on a busy server.", isOn: $chat)
            .padding(.top, 12)
            CPField(label: "Your name in chat", hint: "Messages you send from the Chat tab show in-game as <\(chatName.isEmpty ? "Host" : chatName)> …") {
                TextField(cp: "Host", text: $chatName).textFieldStyle(.cp)
            }
            .padding(.top, 12)
        }
    }
}

/// A small drawing of the window in that theme. Two of them share the row.
private struct ThemeSwatch: View {
    let theme: CPThemeID
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let p = theme.palette(ThemeStore.shared.accent)
        Button(action: action) {
            VStack(spacing: 8) {
                HStack(spacing: 5) {
                    VStack(alignment: .leading, spacing: 5) {
                        RoundedRectangle(cornerRadius: 4).fill(p.accents.accent.color).frame(height: 10)
                        ForEach(0..<2, id: \.self) { _ in RoundedRectangle(cornerRadius: 2).fill(p.surface4.color).frame(height: 6) }
                        Spacer(minLength: 0)
                    }
                    .padding(6).frame(width: 52)
                    .background(p.solid.color, in: RoundedRectangle(cornerRadius: 7))
                    VStack(alignment: .leading, spacing: 5) {
                        RoundedRectangle(cornerRadius: 2).fill(p.ink.color).frame(width: 46, height: 6)
                        RoundedRectangle(cornerRadius: 2).fill(p.inkFaint.color).frame(width: 70, height: 5)
                        Spacer(minLength: 0)
                    }
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.solid.color, in: RoundedRectangle(cornerRadius: 7))
                }
                .padding(8).frame(height: 84)
                .background(p.backdrop.color, in: RoundedRectangle(cornerRadius: CPRadius.md, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: CPRadius.md, style: .continuous)
                    .strokeBorder(selected ? CPColor.focus : CPColor.line, lineWidth: selected ? 2 : 1))
                Text(theme.label).font(CPFont.caption(.medium)).foregroundStyle(selected ? CPColor.ink : CPColor.inkDim)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .cpPlain()
        .accessibilityLabel("\(theme.label) theme")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct AccentSwatch: View {
    let accent: CPAccentID
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let shades = ThemeStore.shared.theme == .light ? accent.light : accent.dark
        Button(action: action) {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: CPRadius.sm, style: .continuous).fill(shades.accent.color)
                    .frame(height: 26)
                    .overlay { if selected { Image(icon: "check").font(CPIcon.micro(.bold)).foregroundStyle(shades.onAccent.color) } }
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: CPRadius.md, style: .continuous).strokeBorder(selected ? CPColor.focus : .clear, lineWidth: 2))
                Text(accent.label).font(CPFont.tiny()).foregroundStyle(selected ? CPColor.ink : CPColor.inkDim).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .cpPlain()
        .accessibilityLabel("\(accent.label) accent")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Account (install id, app lock, remote access)

private struct AccountSettings: View {
    var body: some View {
        SettingsCard(title: "This install", symbol: "user",
                     description: "A random id for this install of OMNIServers — not you, not your servers' content. It's written into a server's hidden .craftpanel-meta.json when OMNIServers creates or adopts it. Nothing leaves your machine on its own.") {
            CopyRow(value: Attribution.installID)
        }
        LockSettingsCard()
        RemoteAccessCard()
    }
}

struct CopyRow: View {
    let value: String
    @State private var copied = false
    var body: some View {
        HStack {
            Text(value).font(CPFont.mono(12)).foregroundStyle(CPColor.inkDim).textSelection(.enabled)
                .lineLimit(1).truncationMode(.middle)
            Spacer()
            Button(copied ? "Copied" : "Copy") {
                Toasts.shared.copy(value, what: "Value")
                copied = true
                Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
            }
            .cpButton(.secondary, size: .sm)
        }
        .padding(8)
        .background(CPColor.surface2, in: RoundedRectangle(cornerRadius: CPRadius.sm))
    }
}

private struct LockSettingsCard: View {
    @State private var isSet = AppLock.shared.isSet
    @State private var current = ""
    @State private var newPin = ""
    @State private var confirm = ""
    private enum Work { case save, remove }
    @State private var work: Work?
    @State private var error: String?
    @State private var note: String?

    var body: some View {
        SettingsCard(title: "App lock", symbol: "lock",
                     description: "Asks for a PIN (or Touch ID) when OMNIServers opens. It keeps someone at your desk out of this app — it doesn't encrypt your servers.") {
            VStack(alignment: .leading, spacing: 10) {
                if isSet {
                    CPField(label: "Current PIN") { SecureField("", text: $current).textFieldStyle(.cp) }
                }
                CPField(label: isSet ? "New PIN" : "PIN", hint: "At least 4 characters.") {
                    SecureField("", text: $newPin).textFieldStyle(.cp)
                }
                CPField(label: "Confirm new PIN") { SecureField("", text: $confirm).textFieldStyle(.cp) }
                if let error { Text(error).font(CPFont.tiny()).foregroundStyle(CPColor.bad) }
                if let note { Text(note).font(CPFont.tiny()).foregroundStyle(CPColor.ok) }
                HStack {
                    Button(isSet ? "Change PIN" : "Set PIN") { Task { await save() } }
                        .cpButton(.primary, size: .sm, busy: work == .save)
                        .disabled(work != nil || newPin.isEmpty || newPin != confirm || (isSet && current.isEmpty))
                    if isSet {
                        Button("Remove lock") { Task { await remove() } }
                            .cpButton(.danger, size: .sm, busy: work == .remove)
                            .disabled(work != nil || current.isEmpty)
                    }
                }
            }
        }
    }

    private func save() async {
        work = .save; error = nil; note = nil
        defer { work = nil }
        let lock = AppLock.shared, cur = current, pin = newPin, wasSet = isSet
        do {
            try await Task.detached {
                if wasSet, !lock.check(pin: cur) { throw RconServiceError.message("That PIN isn't right.") }
                try lock.set(pin: pin)
            }.value
            isSet = true; current = ""; newPin = ""; confirm = ""
            note = wasSet ? "PIN updated." : "PIN set."
        } catch { self.error = error.localizedDescription }
    }

    private func remove() async {
        work = .remove; error = nil; note = nil
        defer { work = nil }
        let lock = AppLock.shared, cur = current
        do {
            try await Task.detached { try lock.clear(currentPin: cur) }.value
            isSet = false; current = ""; newPin = ""; confirm = ""
            note = "Lock removed."
        } catch { self.error = error.localizedDescription }
    }
}

private struct RemoteAccessCard: View {
    @State private var api = RemoteAPIServer.shared
    @State private var grant: PageGrant?
    @State private var pairing: String?
    @State private var error: String?

    var body: some View {
        SettingsCard(title: "Remote access", symbol: "smartphone",
                     description: "A small local API the OMNIServers Discord bot and phone app use to see and control your servers. Off by default. Anyone with the token can start, stop and send commands.") {
            VStack(alignment: .leading, spacing: 0) {
                CPSwitchRow(title: "Remote access", hint: api.running ? "Listening on port \(api.config.port)." : (api.lastError ?? "Off."), divider: false,
                            isOn: Binding(get: { api.config.enabled }, set: { api.setEnabled($0) }))
                CPSwitchRow(title: "Allow other devices",
                            hint: "Needed for the phone app. Off = only apps on this Mac (like the Discord bot) can connect.",
                            isOn: Binding(get: { api.config.allowRemote }, set: { v in
                                if v { grant = PagePermission.shared.request(.otherDevices) { api.setAllowRemote(true) } }
                                else { PagePermission.shared.allow(.otherDevices); api.setAllowRemote(false) }
                            }))
                .padding(.top, 12)
                if api.config.enabled {
                    CPField(label: "Token only", hint: "For manual host/port/token entry, or PANEL_TOKEN for the bot.") {
                        CopyRow(value: api.config.token)
                    }
                    .padding(.top, 12)
                    HStack {
                        Button("Pair phone…") { Task { await pair() } }.cpButton(.secondary, size: .sm)
                        Button("New token") { api.regenerateToken(); pairing = nil }.cpButton(.secondary, size: .sm)
                    }
                    .padding(.top, 10)
                    if let pairing {
                        HStack(alignment: .top, spacing: 12) {
                            if let img = QRCode.image(for: pairing, scale: 5) {
                                Image(nsImage: img).interpolation(.none).resizable().frame(width: 140, height: 140)
                            }
                            CopyRow(value: pairing)
                        }
                        .padding(.top, 10)
                    }
                    if let error { Text(error).font(CPFont.tiny()).foregroundStyle(CPColor.bad).padding(.top, 6) }
                }
            }
        }
        .cpGrant($grant)
        .onAppear { if api.config.allowRemote { PagePermission.shared.allow(.otherDevices) } }
    }

    private func pair() async {
        error = nil
        do { pairing = try await api.pairPayload() } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Updates

private struct UpdateSettings: View {
    @State private var checking = false
    @State private var result: UpdateCheck?
    @State private var installing = false
    @State private var status: String?
    @State private var failure: String?
    @State private var auto = AppDefaults.autoCheckUpdates

    var body: some View {
        SettingsCard(title: "Updates", symbol: "download",
                     description: "OMNIServers \(Bundle.main.shortVersion). New versions come from the OMNIServers releases page on GitHub.") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Button(checking ? "Checking…" : "Check for updates") { Task { await check() } }
                        .cpButton(.primary, size: .sm, busy: checking).disabled(installing)
                    if let r = result, r.newer, r.downloadURL != nil {
                        Button(installing ? "Updating…" : "Update to \(r.latest ?? "")") { Task { await install(r) } }
                            .cpButton(.secondary, size: .sm, busy: installing)
                    }
                }
                if let r = result {
                    if let u = r.unavailable {
                        Text(u).font(CPFont.caption()).foregroundStyle(CPColor.inkFaint)
                    } else if r.newer, let latest = r.latest {
                        Text("Version \(latest) is available.").font(CPFont.caption()).foregroundStyle(CPColor.accentSoft)
                        if r.downloadURL == nil, let url = r.url {
                            Link("Open the release page", destination: url).tint(CPColor.accentSoft).font(CPFont.caption())
                        }
                    } else {
                        Text("You're on the latest version.").font(CPFont.caption()).foregroundStyle(CPColor.ok)
                    }
                }
                if let status { Text(status).font(CPFont.caption()).foregroundStyle(CPColor.inkFaint) }
                if let failure { Text(failure).font(CPFont.caption()).foregroundStyle(CPColor.bad) }
                CPSwitchRow(title: "Check automatically", hint: "Looks for a new version when OMNIServers opens.", isOn: $auto)
                .onChange(of: auto) { _, v in AppDefaults.autoCheckUpdates = v }
            }
        }
    }

    private func check() async {
        checking = true; failure = nil; status = nil
        result = await UpdateChecker.check()
        checking = false
    }

    private func install(_ r: UpdateCheck) async {
        guard let dmg = r.downloadURL else { return }
        installing = true; failure = nil
        defer { installing = false }
        do {
            let staged = try await UpdateInstaller.prepare(dmg: dmg) { text in Task { @MainActor in status = text } }
            if UpdateInstaller.canReplaceInPlace() {
                status = "Restarting into the new version…"
                try UpdateInstaller.swapAndRelaunch(staged: staged)
                NSApp.terminate(nil)
            } else {
                status = nil
                NSWorkspace.shared.activateFileViewerSelecting([staged.appending(path: "OMNIServers.app")])
                failure = "This copy can't replace itself where it is. The new OMNIServers is selected in Finder: drag it into Applications."
            }
        } catch {
            failure = error.localizedDescription
        }
    }
}

extension Bundle {
    var shortVersion: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }
}

// MARK: - Java

private struct JavaSettings: View {
    @State private var runtimes: [JavaInfo] = []
    @State private var loading = true
    @State private var installing: UInt8?
    @State private var progress: String?
    @State private var error: String?

    var body: some View {
        SettingsCard(title: "Java runtimes", symbol: "cpu",
                     description: "Minecraft needs a matching Java: 1.20.5+ needs 21, 1.18–1.20.4 needs 17, 26.x needs 25. OMNIServers can install a verified Eclipse Temurin runtime for you — checksum-checked, kept in its own folder, never touching your system Java.") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach([UInt8(17), 21, 25], id: \.self) { f in
                    HStack {
                        Text("Java \(f)").font(CPFont.body(.medium))
                        Spacer()
                        if let p = JavaInstaller.installedPath(feature: f) {
                            Badge(text: "Installed", tone: .ok, symbol: "check")
                            Button("Reveal") { NSWorkspace.shared.selectFile(p, inFileViewerRootedAtPath: "") }.cpButton(.secondary, size: .sm)
                        } else {
                            Button(installing == f ? "Installing…" : "Install") { Task { await install(f) } }
                                .cpButton(.secondary, size: .sm, busy: installing == f).disabled(installing != nil)
                        }
                    }
                    .padding(.vertical, 4)
                }
                if let progress { Text(progress).font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint) }
                if let error { Text(error).font(CPFont.tiny()).foregroundStyle(CPColor.bad) }
            }
        }
        SettingsCard(title: "Found on this Mac", symbol: "search") {
            VStack(alignment: .leading, spacing: 6) {
                if loading {
                    ProgressView().controlSize(.small)
                } else if runtimes.isEmpty {
                    Text("No Java found. Install one above.").font(CPFont.caption()).foregroundStyle(CPColor.inkFaint)
                } else {
                    ForEach(runtimes, id: \.path) { r in
                        HStack {
                            Text("Java \(r.major)").font(CPFont.caption(.medium)).frame(width: 60, alignment: .leading)
                            Text(r.path).font(CPFont.mono(11)).foregroundStyle(CPColor.inkDim).lineLimit(1).truncationMode(.middle)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
        .task { await reload() }
    }

    private func reload() async {
        loading = true
        runtimes = await JavaProbe.listRuntimes()
        loading = false
    }

    private func install(_ f: UInt8) async {
        installing = f; error = nil; progress = nil
        defer { installing = nil }
        do {
            let info = try await JavaInstaller.install(feature: f) { p in
                Task { @MainActor in progress = p.message }
            }
            progress = "Java \(info.major) installed."
            await reload()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Backups

private struct BackupSettings: View {
    @State private var keep = Double(AppDefaults.backupKeep)
    var body: some View {
        SettingsCard(title: "Local backup retention", symbol: "archive",
                     description: "How many zip backups each server keeps before the oldest scheduled ones are pruned. Pre-restore safety backups are never pruned.") {
            CPField(label: "Keep newest", hint: "0 = unlimited") {
                HStack {
                    CPStepper(value: Binding(get: { Int(keep) }, set: { keep = Double($0) }), range: 0...500, label: "Backups to keep", tall: true)
                        .onChange(of: keep) { _, v in AppDefaults.backupKeep = Int(v) }
                    Text(keep == 0 ? "Unlimited" : keep == 1 ? "backup" : "backups").font(CPFont.body()).foregroundStyle(CPColor.inkDim)
                }
            }
        }
    }
}

// MARK: - Diagnostics

private struct DiagnosticsSettings: View {
    @Query(sort: \ServerRecord.createdAt) private var servers: [ServerRecord]
    @State private var running = false
    @State private var report: DoctorReport?
    @State private var description = ""
    @State private var selectedServerID: UUID?
    @State private var reportStatus: String?

    var body: some View {
        SettingsCard(title: "Health check", symbol: "activity",
                     description: "Checks Java, free disk space and whether each server's port is free.") {
            VStack(alignment: .leading, spacing: 8) {
                Button(running ? "Checking…" : "Run health check") { Task { await run() } }
                    .cpButton(.primary, size: .sm, busy: running)
                if let report {
                    ForEach(report.checks, id: \.id) { c in
                        HStack(alignment: .top, spacing: 8) {
                            Image(icon: c.ok ? "check-circle" : "alert")
                                .foregroundStyle(c.ok ? CPColor.ok : CPColor.warn)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(c.label).font(CPFont.caption(.medium))
                                Text(c.detail).font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
                            }
                        }
                    }
                }
            }
        }

        SettingsCard(title: "Report a problem", symbol: "alert",
                     description: "Save a report you can send for help. It includes system checks and, if selected, one server's recent log. User and computer names, local IPs, and credential-like log lines are removed.") {
            VStack(alignment: .leading, spacing: 10) {
                TextField(cp: "What happened? (optional)", text: $description, axis: .vertical)
                    .lineLimit(3...6)
                    .textFieldStyle(.cp)
                CPField(label: "Include the recent log of") {
                    CPSelect(label: "Include the recent log of", selection: $selectedServerID,
                             options: [(UUID?.none, "No server log")] + servers.map { (Optional($0.id), $0.name) })
                }
                Button("Save report…") { Task { await saveReport() } }
                    .cpButton(.primary, size: .sm)
                if let reportStatus { Text(reportStatus).font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint).textSelection(.enabled) }
            }
        }
    }

    private func run() async {
        running = true
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        report = await Doctor.run(servers: servers, appDataDir: dir)
        running = false
    }

    private func saveReport() async {
        reportStatus = "Preparing report…"
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        do {
            let temp = try await ProblemReport.build(description: description, servers: servers,
                                                     selectedServerID: selectedServerID, appDataDir: dir)
            let panel = NSSavePanel()
            panel.title = "Save OMNIServers problem report"
            panel.nameFieldStringValue = temp.lastPathComponent
            panel.allowedContentTypes = [.zip]
            guard panel.runModal() == .OK, let destination = panel.url else {
                try? FileManager.default.removeItem(at: temp)
                reportStatus = "Report not saved."
                return
            }
            try FileManager.default.copyItem(at: temp, to: destination)
            try? FileManager.default.removeItem(at: temp)
            reportStatus = "Saved to \(destination.path)"
        } catch {
            reportStatus = "Could not save report: \(error.localizedDescription)"
        }
    }
}

// MARK: - About

private struct AboutSettings: View {
    var body: some View {
        SettingsCard(title: "OMNIServers", symbol: "info") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    LogoMark(size: 40)
                    VStack(alignment: .leading) {
                        Text("OMNIServers").font(CPFont.cardTitle())
                        Text("Version \(Bundle.main.shortVersion) · native macOS")
                            .font(CPFont.caption()).foregroundStyle(CPColor.inkFaint)
                    }
                }
                Text("Run your own Minecraft server — without the config files, the terminal, or the port-forwarding headache.")
                    .font(CPFont.caption()).foregroundStyle(CPColor.inkDim)
                HStack(spacing: 8) {
                    Link("Join the Discord", destination: URL(string: "https://discord.gg/SQwCjE38Jt")!)
                    Link("Source code (GPL-3.0)", destination: URL(string: "https://github.com/Rashica07/OMNIServers")!)
                }
                .font(CPFont.caption()).tint(CPColor.accentSoft)
                Text("Allo typeface (SIL OFL 1.1). Icons from Lucide (ISC).").font(CPFont.caption()).foregroundStyle(CPColor.inkFaint)
            }
        }
    }
}
