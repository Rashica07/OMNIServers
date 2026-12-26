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

    private var dir: URL { URL(fileURLWithPath: server.path) }
    private var dirty: Bool { saved != nil && saved != draft }

    var body: some View {
        SettingsCard(title: "OMNIHost", symbol: "zap",
                     description: "Settings for this server. Saved to pumpkin.toml and used the next time it starts.") {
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
        .task(id: server.id) { load() }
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
