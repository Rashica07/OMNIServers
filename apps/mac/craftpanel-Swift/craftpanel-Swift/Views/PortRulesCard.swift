import SwiftUI
import SwiftData
import AppKit

/// "Port rules": pick what the server needs open (preset or your own TCP/UDP ports), see problems before
/// friends hit them, and copy a plain request for whoever runs the router. Mirror of the Windows card.
struct PortRulesCard: View {
    let server: ServerRecord
    @Query private var allServers: [ServerRecord]
    @Environment(ProcessManager.self) private var processes

    @State private var presetID = ""
    @State private var rules: [PortRule] = []
    @State private var saved: [PortPreset] = PortRules.loadSaved(PortRules.savedFile)
    @State private var newName = ""
    @State private var copied = false

    private var presets: [PortPreset] { PortRules.builtIn + saved }

    private var otherPorts: Set<Int> {
        Set(allServers.filter { $0.id != server.id }.map { Int(NetworkInfo.port(serverDir: URL(fileURLWithPath: $0.path))) })
    }

    private var issues: [RuleIssue] {
        let running = processes.isRunning(server.id)
        return PortRules.validate(rules)
            + PortRules.findConflicts(rules, portsOfOtherServers: otherPorts) { running ? true : PortRules.portFree($0, $1) }
    }

    var body: some View {
        SettingsCard(title: "Port rules", symbol: "shield",
                     description: "Pick what this server needs open. OMNIServers checks for clashes and gives you a message to send to whoever runs your router.") {
            VStack(alignment: .leading, spacing: 10) {
                chips
                if let p = presets.first(where: { $0.id == presetID }), !p.note.isEmpty {
                    Text(p.note).font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
                }
                ForEach(rules.indices, id: \.self) { i in row(i) }
                HStack(spacing: 8) {
                    Button { rules.append(PortRule(proto: .tcp, port: 25565)) } label: { Label("Add port", icon: "plus") }
                    Spacer()
                    Button(copied ? "Copied" : "Copy request") { copyRequest() }.disabled(rules.isEmpty || issues.contains { $0.level == .error })
                }
                ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                    Label(issue.message, icon: issue.level == .error ? "alert-octagon" : "alert")
                        .font(CPFont.tiny()).foregroundStyle(issue.level == .error ? CPColor.bad : CPColor.warn)
                        .fixedSize(horizontal: false, vertical: true)
                }
                saveRow
            }
        }
        .onAppear {
            guard presetID.isEmpty else { return }
            choose(defaultPreset)
            // a Java server with Geyser: Java port plus Geyser's own port, TCP and UDP
            if let g = BedrockNetwork.defaultGeyserRules(serverDir: URL(fileURLWithPath: server.path), serverType: server.serverType) {
                presetID = "minecraft-geyser"; rules = g
            }
        }
    }

    private var defaultPreset: PortPreset {
        PortRules.builtIn.first { $0.id == (server.serverType == .bedrock ? "minecraft-bedrock" : "minecraft-java") } ?? PortRules.builtIn[0]
    }

    /// The preset buttons as even rows of at most three: in one row of eight their names were cut off
    /// ("Minecr…" twice). Every row fills the width.
    static func rows<T>(_ items: [T], most: Int = 3) -> [[T]] {
        guard !items.isEmpty else { return [] }
        let count = (items.count + most - 1) / most
        var start = 0
        return (0..<count).map { row in
            let size = items.count / count + (row < items.count % count ? 1 : 0)
            defer { start += size }
            return Array(items[start..<start + size])
        }
    }

    private var chips: some View {
        VStack(spacing: 6) {
            ForEach(Array(Self.rows(presets).enumerated()), id: \.offset) { _, line in
                HStack(spacing: 6) {
                    ForEach(line) { chip($0) }
                }.fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func chip(_ p: PortPreset) -> some View {
        Button { choose(p) } label: {
            let on = presetID == p.id
            Text(p.name).font(CPFont.caption(on ? .semibold : .medium)).lineLimit(2).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6).padding(.horizontal, 6)
                .background(on ? CPColor.accentMuted : CPColor.surface3, in: RoundedRectangle(cornerRadius: CPRadius.sm, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: CPRadius.sm, style: .continuous).strokeBorder(on ? CPColor.accent.opacity(0.7) : .clear, lineWidth: 1))
                .foregroundStyle(on ? CPColor.accentSoft : CPColor.inkDim)
        }.cpPlain()
    }

    private func row(_ i: Int) -> some View {
        HStack(spacing: 8) {
            CPSelect(label: "Protocol", selection: $rules[i].proto, options: PortProtocol.allCases.map { ($0, $0.label) }, small: true).frame(width: 120)
            TextField("Port", value: $rules[i].port, format: .number.grouping(.never))
                .controlSize(.small).font(CPFont.mono(13)).frame(width: 84)
            TextField(cp: "Label", text: $rules[i].label).controlSize(.small)
            IconButton(icon: "trash", size: 28, help: "Remove this rule") { rules.remove(at: i) }
        }
    }

    private var saveRow: some View {
        HStack(spacing: 8) {
            TextField(cp: "Name this set to reuse it", text: $newName).textFieldStyle(.cp)
            Button("Save preset") { saveCurrent() }
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty || rules.isEmpty)
            if let p = saved.first(where: { $0.id == presetID }) {
                Button("Delete", role: .destructive) { saved.removeAll { $0.id == p.id }; PortRules.save(PortRules.savedFile, saved); choose(defaultPreset) }
            }
        }
    }

    private func choose(_ p: PortPreset) { presetID = p.id; rules = p.rules }

    private func saveCurrent() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        let p = PortPreset(id: "user-" + UUID().uuidString.prefix(8).lowercased(), name: name, note: "Your saved ports.", rules: rules, builtIn: false)
        saved.append(p); PortRules.save(PortRules.savedFile, saved); newName = ""; choose(p)
    }

    private func copyRequest() {
        Toasts.shared.copy(PortRules.summary(name: server.name, rules: rules), what: "Port request", detail: "Send it to whoever manages your router")
        copied = true
        Task { try? await Task.sleep(for: .milliseconds(1500)); copied = false }
    }
}
