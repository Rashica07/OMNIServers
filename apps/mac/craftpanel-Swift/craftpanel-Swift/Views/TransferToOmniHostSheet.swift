import SwiftUI
import SwiftData

/// "Move this server to OMNIHost": a popup that shows what moves, what doesn't, and does the copy.
/// The Java server stays exactly as it is.
struct TransferToOmniHostSheet: View {
    let server: ServerRecord
    var onCreated: (ServerRecord) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ProcessManager.self) private var processes

    /// What will be copied, once it has been looked at. It stays on screen if the move fails, with the name as typed.
    @State private var plan: OmniHostTransfer.Plan?
    @State private var progress: String?
    @State private var failure: String?
    @State private var newName = ""

    private var running: Bool { processes.isRunning(server.id) }
    private var sourceDir: URL { URL(fileURLWithPath: server.path) }
    private var destDir: URL { sourceDir.deletingLastPathComponent().appending(path: newName.trimmingCharacters(in: .whitespaces), directoryHint: .isDirectory) }

    var body: some View {
        CPWindow(title: WindowWords.moveTitle, line: WindowWords.moveLine(server.name), error: failure,
                 verb: plan == nil && failure != nil ? nil : WindowWords.moveVerb, busy: progress != nil,
                 ready: plan != nil && !running && !newName.trimmingCharacters(in: .whitespaces).isEmpty,
                 action: { if let plan { Task { await run(plan) } } }) {
            if let plan {
                details(plan)
            } else if failure == nil {
                Text("Looking at your server…").font(CPFont.caption()).foregroundStyle(CPColor.inkDim)
                CPSkeleton(rows: 2)
            }
            if let progress { Text(progress).font(CPFont.caption()).foregroundStyle(CPColor.inkDim) }
        }
        .task { await load() }
    }

    @ViewBuilder private func details(_ plan: OmniHostTransfer.Plan) -> some View {
        let s = plan.settings
        SettingsCard(title: "What is copied", symbol: "check-circle") {
            row("Your world (\(OmniHostTransfer.format(plan.worldBytes))), copied, then updated to Minecraft \(PumpkinEngine.minecraftVersion)")
            row("Settings: port \(s.port), \(s.maxPlayers) players, \(s.gamemode), \(s.difficulty), \(s.onlineMode ? "online" : "offline") mode")
            if plan.playerCount > 0 {
                row("\(plan.playerCount) player\(plan.playerCount == 1 ? "" : "s"): inventory, position, stats and advancements")
            }
            if !plan.lists.isEmpty {
                row("Player lists: \(plan.lists.map { $0.replacingOccurrences(of: ".json", with: "") }.joined(separator: ", "))")
            }
            row(plan.hasIcon ? "Your server icon" : "The OMNIHost icon")
        }

        if plan.modCount + plan.pluginCount > 0 {
            CPBanner(tone: .warn, message: OmniHostTransfer.leftBehindSummary(plan))
        }
        Text("Your Java server is not changed. It stays as your backup. Both use port \(String(s.port)), so stop one before starting the other. OMNIHost is experimental: mobs and villagers aren't finished yet.")
            .font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint).fixedSize(horizontal: false, vertical: true)

        CPField(label: "Name of the new server", hint: "Made next to the old one") {
            TextField("", text: $newName).textFieldStyle(.cp).disabled(progress != nil)
        }
        if running { CPBanner(tone: .warn, message: "Stop the Java server first so its world isn't copied half-written.") }
    }

    private func row(_ text: String) -> some View {
        Label(text, icon: "check-circle").font(CPFont.caption()).foregroundStyle(CPColor.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func load() async {
        guard OmniHostTransfer.canTransfer(server.serverType) else { failure = OmniHostTransfer.TransferError.notJava.localizedDescription; return }
        let dir = sourceDir, name = server.name
        do {
            let plan = try await Task.detached { try OmniHostTransfer.plan(sourceDir: dir, name: name) }.value
            newName = "\(server.name) (OMNIHost)"
            self.plan = plan
        } catch { failure = error.localizedDescription }
    }

    private func run(_ plan: OmniHostTransfer.Plan) async {
        let dest = destDir
        do {
            failure = nil; progress = "Preparing the OMNIHost engine…"
            let engine = try await PumpkinEngine.ensureInstalled { p in Task { @MainActor in progress = p.message } }
            try await OmniHostTransfer.perform(plan, to: dest) { msg in Task { @MainActor in progress = msg } }
            let record = ServerRecord(name: newName.trimmingCharacters(in: .whitespaces), path: dest.path, serverType: .omnihost,
                                      launchTarget: engine.path, mcVersion: PumpkinEngine.minecraftVersion, javaPath: "", ramMB: server.ramMB)
            Attribution.stamp(serverDir: dest, origin: "transferred")
            modelContext.insert(record)
            onCreated(record)
            Toasts.shared.show("Moved to OMNIHost", detail: "\(record.name) is in your server list. Your Java server is unchanged.")
            dismiss()
        } catch {
            progress = nil
            failure = error.localizedDescription
        }
    }
}
