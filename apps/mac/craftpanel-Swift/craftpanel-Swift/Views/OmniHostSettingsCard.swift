import SwiftUI

/// OMNIHost keeps its settings in `pumpkin.toml`, not `server.properties`, so it gets its own card.
/// The engine reads the file at start, so changes need the server stopped.
struct OmniHostSettingsCard: View {
    let server: ServerRecord
    let isRunning: Bool

    @State private var draft = PumpkinConfig.Editable(onlineMode: true, motd: "", maxPlayers: 20, gamemode: "survival", difficulty: "normal")
    @State private var saved: PumpkinConfig.Editable?
    @State private var note: String?
    @State private var errorText: String?
    @Environment(ProcessManager.self) private var processes
    @State private var engine = EngineState()
    @State private var engineWork: String?
    @State private var engineError: String?
    @State private var confirmUpdate = false

    /// What the engine row shows, worked out off the main thread (it looks at the world's files).
    private nonisolated struct EngineState: Equatable, Sendable {
        var minecraft: String?
        var missing = false
        var update: String?
    }

    private var dir: URL { URL(fileURLWithPath: server.path) }
    private var dirty: Bool { saved != nil && saved != draft }

    var body: some View {
        SettingsCard(title: "OMNIHost", symbol: "zap",
                     description: "Settings for this server. Saved to pumpkin.toml and used the next time it starts.") {
            engineSection
            if saved == nil {
                Text("No settings file yet. Start the server once to create it.")
                    .font(CPFont.caption()).foregroundStyle(CPColor.inkFaint)
            } else {
                CPSwitchRow(title: "Online mode (Mojang sign-in)", divider: false, isOn: $draft.onlineMode).disabled(isRunning)
                if !draft.onlineMode {
                    Label("Offline mode: anyone can join with any name, including as an operator's name. Use it only with people you trust.",
                          icon: "alert")
                        .font(CPFont.tiny()).foregroundStyle(CPColor.warn)
                }
                HStack(spacing: 12) {
                    CPField(label: "Gamemode") {
                        CPSelect(label: "Gamemode", selection: $draft.gamemode, options: ["survival", "creative", "adventure", "spectator"], capitalized: true).disabled(isRunning)
                    }
                    CPField(label: "Difficulty") {
                        CPSelect(label: "Difficulty", selection: $draft.difficulty, options: ["peaceful", "easy", "normal", "hard"], capitalized: true).disabled(isRunning)
                    }
                    CPField(label: "Max players") {
                        CPStepper(value: $draft.maxPlayers, range: 1...1000, label: "Max players", tall: true).disabled(isRunning)
                    }
                }
                CPField(label: "Message of the day", hint: "Shown in your friends' server list") {
                    TextField(cp: "A Minecraft Server", text: $draft.motd).textFieldStyle(.cp).disabled(isRunning)
                }
                HStack {
                    Button("Save") { save() }.cpButton(.primary, size: .sm).disabled(isRunning || !dirty)
                    if isRunning { Text("Stop the server to change these.").font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint) }
                    else if let note { Text(note).font(CPFont.tiny()).foregroundStyle(CPColor.ok) }
                }
                if let errorText { Text(errorText).font(CPFont.tiny()).foregroundStyle(CPColor.warn) }
            }
        }
        .task(id: server.id) { load(); await lookAtEngine() }
        .onChange(of: isRunning) { Task { await lookAtEngine() } }
        .cpConfirm($confirmUpdate, icon: "refresh", title: "Update to Minecraft \(engine.update ?? "")?",
                   message: "OMNIServers makes a checked backup first, then updates the world. Players then need Minecraft \(engine.update ?? ""). The only way back is to restore the backup.",
                   verb: "Back up and update") { Task { await update() } }
    }

    @ViewBuilder private var engineSection: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(engine.minecraft.map { "Minecraft \($0)" } ?? "Its own engine program").font(CPFont.body(.medium)).foregroundStyle(CPColor.ink)
                Text(engineLine).font(CPFont.tiny()).foregroundStyle(engine.missing ? CPColor.warn : CPColor.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if engine.missing {
                Button("Download engine") { Task { await download() } }.cpButton(.primary, size: .sm).disabled(engineWork != nil)
            } else if engine.update != nil {
                Button("Update world") { confirmUpdate = true }.cpButton(.primary, size: .sm).disabled(isRunning || engineWork != nil)
            }
        }
        if let engineError { Text(engineError).font(CPFont.tiny()).foregroundStyle(CPColor.warn).fixedSize(horizontal: false, vertical: true) }
    }

    private var engineLine: String {
        if let engineWork { return engineWork }
        if engine.missing { return "The engine for this version isn't on this Mac yet (about 200 MB)." }
        if let v = engine.update { return isRunning ? "Minecraft \(v) is available. Stop the server to update." : "Minecraft \(v) is available. A backup is made first." }
        return engine.minecraft == nil ? "OMNIServers doesn't update this one." : "Up to date."
    }

    private func lookAtEngine() async {
        let dir = dir, target = server.launchTarget
        engine = await Task.detached {
            guard let tag = OmniHostAdapter.engineTag(launchTarget: target, serverDir: dir) else { return EngineState() }
            return EngineState(minecraft: PumpkinEngine.minecraft(ofTag: tag),
                               missing: OmniHostAdapter.resolveBinary(launchTarget: target, serverDir: dir) == nil,
                               update: OmniHostUpdate.available(serverDir: dir, launchTarget: target)?.minecraft)
        }.value
    }

    private func download() async {
        guard let tag = OmniHostAdapter.engineTag(launchTarget: server.launchTarget, serverDir: dir) else { return }
        engineError = nil; engineWork = "Downloading…"
        defer { engineWork = nil }
        do {
            server.launchTarget = try await PumpkinEngine.ensureInstalled(tag: tag) { p in Task { @MainActor in if engineWork != nil { engineWork = p.message } } }.path
        } catch { engineError = error.localizedDescription }
        await lookAtEngine()
    }

    private func update() async {
        let runtime = processes.runtime(for: server.id)
        guard !runtime.isRunning, runtime.maintenance == nil else { return }
        runtime.maintenance = "This server's world is being updated. Wait until it's done."   // nothing may start it meanwhile
        engineError = nil; engineWork = "Getting ready…"
        defer { engineWork = nil; runtime.maintenance = nil }
        do {
            let new = try await OmniHostUpdate.run(serverDir: dir, launchTarget: server.launchTarget) { m in
                Task { @MainActor in if engineWork != nil { engineWork = m } }
            }
            server.launchTarget = new.path
            server.mcVersion = PumpkinEngine.minecraftVersion
            Toasts.shared.show("Updated to Minecraft \(PumpkinEngine.minecraftVersion)", detail: "The backup from before is in Backups.", symbol: "check-circle")
        } catch { engineError = error.localizedDescription }
        await lookAtEngine()
    }

    private func load() {
        let e = PumpkinConfig.read(serverDir: dir)
        saved = e
        if let e { draft = e }
        note = nil; errorText = nil
    }

    private func save() {
        do {
            try PumpkinConfig.apply(draft, serverDir: dir)
            saved = draft
            note = "Saved. Applies on the next start."
            errorText = nil
        } catch {
            errorText = "Couldn't save: \(error.localizedDescription)"
        }
    }
}
