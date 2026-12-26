import SwiftUI
import SwiftData

/// Server settings: OMNIServers's own launch config (name, Java, RAM), the
/// real server.properties editor, MOTD/icon branding, and per-server
/// automation — the direct UI counterpart of the Tauri app's Settings
/// tab, laid out as icon+title+description cards (`SettingsCard`) rather
/// than flat `Form` `Section`s, matching that tab's actual visual
/// language instead of just its field list.
struct SettingsView: View {
    let server: ServerRecord
    @Environment(ProcessManager.self) private var processes
    @Environment(\.modelContext) private var modelContext
    var onRemoved: () -> Void = {}

    @State private var settings: ServerSettingsResult?
    @State private var edited: [String: String] = [:]
    @State private var saving = false
    @State private var errorText: String?
    @State private var savedFlash = false
    @State private var showingRemoveConfirm = false
    @State private var lowSpecMode = "Small survival server"
    @State private var lowSpecPlayers = 2
    @State private var lowSpecStatus: String?
    @State private var showTransfer = false

    private var isRunning: Bool {
        processes.isRunning(server.id)
    }

    var body: some View {
        CPPage {
            launchCard
            if OmniHostTransfer.canTransfer(server.serverType) {
                SettingsCard(title: "Move to OMNIHost", symbol: "zap",
                             description: "Copy this server's world and settings to a fast native OMNIHost server. This server stays as it is.") {
                    Button("Move to OMNIHost…") { showTransfer = true }.cpButton(.secondary, size: .sm)
                }
            }
            if server.serverType.isOmniHost { OmniHostSettingsCard(server: server, isRunning: isRunning) }
            BrandingCard(server: server)
            AutomationCard(server: server)
            if !server.serverType.isBedrock && !server.serverType.isOmniHost {
                JvmArgsCard(server: server)
                ManagementAPICard(server: server)
            }
            PluginConfigSection(server: server)
            if !server.serverType.isBedrock && !server.serverType.isOmniHost { lowSpecCard }
            if server.serverType.isOmniHost {
                // OMNIHost keeps its settings in pumpkin.toml (card above), not server.properties.
                EmptyView()
            } else if let settings, settings.present {
                propertiesCard("Common", symbol: "sliders", fields: settings.common)
                propertiesCard("Advanced", symbol: "wrench", fields: settings.advanced)
                // Expert mode (App Settings → General): every key, raw — Tauri's "raw" view.
                if AppDefaults.expertMode { rawPropertiesCard(settings.all) }
            } else if let settings, !settings.present {
                SettingsCard(title: "server.properties", symbol: "file") {
                    Text("No server.properties yet — start the server once to generate it.")
                        .font(CPFont.caption())
                        .foregroundStyle(CPColor.inkFaint)
                }
            } else {
                ProgressView().padding(20).frame(maxWidth: .infinity)
            }

            onDiskCard
            removeServerCard

            if let errorText {
                Label(errorText, icon: "alert")
                    .foregroundStyle(CPColor.warn)
                    .font(CPFont.caption())
            }
        }
        .navigationTitle(server.name)
        .sheet(isPresented: $showTransfer) { TransferToOmniHostSheet(server: server) }
        .cpConfirm($showingRemoveConfirm, icon: "trash", title: "Remove \(server.name)?",
                   message: "Takes it out of OMNIServers's list. Your world and files stay exactly where they are on disk.",
                   verb: "Remove", danger: true) { removeServer() }
        .toolbar {
            ToolbarItem {
                if savedFlash {
                    Label("Saved", icon: "check-circle")
                        .foregroundStyle(CPColor.ok)
                        .font(CPFont.caption())
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !edited.isEmpty {
                HStack(spacing: 10) {
                    Image(icon: "alert").foregroundStyle(CPColor.warn)
                    Text("You have unsaved changes").font(CPFont.caption()).foregroundStyle(CPColor.ink)
                    Spacer()
                    Button("Discard") { edited = [:]; Toasts.shared.show("Changes discarded", symbol: "undo-2") }.cpButton(.secondary, size: .sm).disabled(saving)
                    Button(saving ? "Saving…" : "Save changes") { Task { await apply() } }
                        .cpButton(.primary, size: .sm, busy: saving)
                        .keyboardShortcut("s", modifiers: .command)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(CPColor.overlay)
                .overlay(alignment: .top) { Rectangle().fill(CPColor.lineSoft).frame(height: 1) }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: edited.isEmpty)
        .task(id: server.id) {
            reload()
        }
    }

    // MARK: - Launch config (OMNIServers's own record, not server.properties)

    private var launchCard: some View {
        SettingsCard(title: "Launch", symbol: "zap", description: "How OMNIServers starts this server.") {
            LabeledContent("Type", value: server.serverType.label)
            if let v = server.mcVersion {
                LabeledContent("Minecraft version", value: v)
            }
            LabeledContent("Launch target", value: server.launchTarget)
                .font(CPFont.mono(11))
            LabeledContent("Path", value: server.path)
                .font(CPFont.mono(11))
                .lineLimit(1)
                .truncationMode(.middle)

            if !server.serverType.isBedrock && !server.serverType.isOmniHost {
                LabeledContent("Java path") {
                    TextField("", text: Binding(
                        get: { server.javaPath },
                        set: { server.javaPath = $0 }
                    ))
                    .font(CPFont.mono(13))
                    .controlSize(.small)
                    .frame(maxWidth: 360)
                    .disabled(isRunning)
                }
            }

            if !server.serverType.isBedrock && !server.serverType.isOmniHost {
                RamPicker(ramMB: Binding(get: { Double(server.ramMB) }, set: { server.ramMB = UInt32($0) }),
                          kind: RamAdvisor.Kind(serverType: server.serverType), followsInitially: false,
                          disabled: isRunning)
                    .padding(.vertical, 4)
            }

            if isRunning {
                Text("Stop the server to change Java path or memory.")
                    .font(CPFont.tiny())
                    .foregroundStyle(CPColor.inkDim)
            }
        }
    }

    private var lowSpecCard: some View {
        let kind: RamAdvisor.Kind = lowSpecMode == "Skyblock / mini-game" ? .minigame
            : lowSpecMode == "Modded" ? .modded : .vanillaLike
        let system = SystemMemory.current()
        let recommended = RamAdvisor.recommend(kind: kind, players: lowSpecPlayers, safeMaxMB: system.safeMaxMB)
        return SettingsCard(title: "Low-spec server preset", symbol: "gauge",
                            description: "Lowers the chunk distances that use the most memory and CPU, then sets a sensible memory limit for your Mac. Applied while the server is stopped.") {
            LabeledContent("Server type") {
                CPSelect(label: "Server type", selection: $lowSpecMode, options: ["Small survival server", "Skyblock / mini-game", "Modded"], small: true).frame(width: 220)
            }
            LabeledContent("Players") { CPStepper(value: $lowSpecPlayers, range: 1...50, label: "Players") }
            LabeledContent("Suggested memory", value: SystemRAM.format(mb: recommended))
            LabeledContent("Mac safe limit", value: SystemRAM.format(mb: system.safeMaxMB))
            Text("Paper or Purpur usually handles a small server on an older Mac better than Vanilla.")
                .font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
            if let lowSpecStatus {
                Text(lowSpecStatus).font(CPFont.tiny()).foregroundStyle(CPColor.inkDim).textSelection(.enabled)
            }
            Button("Apply low-spec settings") { applyLowSpec(memoryMB: recommended) }
                .cpButton(.secondary, size: .sm).disabled(isRunning)
        }
    }

    private func applyLowSpec(memoryMB: Int) {
        guard !isRunning else { lowSpecStatus = "Stop the server first."; return }
        do {
            _ = try ServerSettings.apply(serverDir: server.path, changes: [("view-distance", "6"), ("simulation-distance", "4")])
            server.ramMB = UInt32(memoryMB)
            lowSpecStatus = "Applied: 6 chunk view distance, 4 chunk simulation distance, and \(SystemRAM.format(mb: memoryMB)) memory. Restart OMNIServers's server to use the memory change."
            reload()
        } catch { lowSpecStatus = "Could not apply the preset: \(error.localizedDescription)" }
    }

    // MARK: - server.properties fields

    @ViewBuilder
    private func propertiesCard(_ title: String, symbol: String, fields: [SettingField]) -> some View {
        SettingsCard(title: title, symbol: symbol) {
            ForEach(fields) { field in
                FieldRow(
                    field: field,
                    current: edited[field.key] ?? field.value,
                    disabled: saving,
                    onChange: { edited[field.key] = $0; savedFlash = false }
                )
            }
        }
    }

    private func rawPropertiesCard(_ all: [(String, String)]) -> some View {
        SettingsCard(title: "All properties (raw)", symbol: "file",
                     description: "Every key in server.properties. Saved with the same button, line-preserving; online-mode is only changed if you change it here.") {
            ForEach(all, id: \.0) { kv in
                HStack {
                    Text(kv.0).font(CPFont.mono(11)).foregroundStyle(CPColor.inkDim)
                        .frame(width: 220, alignment: .leading).lineLimit(1).truncationMode(.middle)
                    TextField("", text: Binding(get: { edited[kv.0] ?? kv.1 },
                                                set: { edited[kv.0] = $0; savedFlash = false }))
                        .controlSize(.small).font(CPFont.mono(12)).disabled(saving)
                }
            }
        }
    }

    // MARK: - On disk / remove

    private var onDiskCard: some View {
        SettingsCard(title: "On disk", symbol: "folder") {
            LabeledContent("Folder", value: server.path)
                .font(CPFont.mono(11))
                .lineLimit(1).truncationMode(.middle)
            LabeledContent("Launches", value: server.launchTarget)
                .font(CPFont.mono(11))
        }
    }

    private var removeServerCard: some View {
        SettingsCard(title: "Remove this server", symbol: "trash") {
            Text("Takes it out of OMNIServers's list. Your world and files stay exactly where they are on disk.")
                .font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
            Button("Remove Server", role: .destructive) {
                showingRemoveConfirm = true
            }
            .disabled(isRunning)
            if isRunning {
                Text("Stop the server first.").font(CPFont.tiny()).foregroundStyle(CPColor.warn)
            }
        }
    }

    private func removeServer() {
        modelContext.delete(server)
        onRemoved()
    }

    // MARK: - Actions

    private func reload() {
        settings = ServerSettings.read(serverDir: server.path, serverType: server.serverType)
        edited = [:]
    }

    private func apply() async {
        guard !edited.isEmpty else { return }
        saving = true
        errorText = nil
        defer { saving = false }
        do {
            _ = try ServerSettings.apply(serverDir: server.path, changes: Array(edited))
            edited = [:]
            reload()
            savedFlash = true
            Toasts.shared.show("Settings saved", detail: isRunning ? "Some changes apply after a restart" : "")
            try? await Task.sleep(for: .seconds(2))
            savedFlash = false
        } catch {
            errorText = error.localizedDescription
        }
    }
}

/// One field's row, its own top-level `View` type (not an inline
/// closure) — same reasoning as `PlayersView`'s `AddRow`.
private struct FieldRow: View {
    let field: SettingField
    let current: String
    let disabled: Bool
    let onChange: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            control
            if let help = field.help {
                Text(help)
                    .font(CPFont.tiny())
                    .foregroundStyle(CPColor.inkDim)
            }
            if let note = field.note {
                Label(note, icon: "alert")
                    .font(CPFont.tiny())
                    .foregroundStyle(CPColor.warn)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var control: some View {
        switch field.kind {
        case .bool:
            CPSwitchRow(title: field.label, divider: false, isOn: Binding(
                get: { current == "true" },
                set: { onChange($0 ? "true" : "false") }
            ))
            .disabled(disabled)

        case .int:
            LabeledContent(field.label) {
                TextField("", text: Binding(
                    get: { current },
                    set: { newValue in
                        // digits (and a leading '-' for the handful of
                        // fields that accept -1, e.g. max-tick-time)
                        let filtered = newValue.filter { $0.isNumber || $0 == "-" }
                        onChange(filtered)
                    }
                ))
                .multilineTextAlignment(.trailing)
                .controlSize(.small)
                .frame(width: 100)
                .font(CPFont.mono(13))
                .disabled(disabled)
            }

        case .enumKind:
            LabeledContent(field.label) {
                CPSelect(label: field.label, selection: Binding(
                    get: { current },
                    set: { onChange($0) }
                ), options: field.options, small: true)
                .frame(width: 180)
                .disabled(disabled)
            }

        case .text:
            LabeledContent(field.label) {
                TextField("", text: Binding(
                    get: { current },
                    set: { onChange($0) }
                ))
                .controlSize(.small)
                .frame(maxWidth: 360)
                .disabled(disabled)
            }
        }
    }
}
