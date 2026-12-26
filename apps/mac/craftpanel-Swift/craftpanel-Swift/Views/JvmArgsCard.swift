import SwiftUI

/// "Java flags" — extra JVM flags for tuners, with an Aikar's-flags
/// preset and a "show launch command" preview. Direct port of
/// `JvmSection.tsx`, backed by `ServerRecord.jvmArgs`/`JvmArgs`.
struct JvmArgsCard: View {
    let server: ServerRecord
    @Environment(ProcessManager.self) private var processes

    @State private var draft = ""
    @State private var saved = ""
    @State private var showLaunchLine = false
    @State private var note: String?

    private var dirty: Bool { draft.trimmingCharacters(in: .whitespaces) != saved.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        SettingsCard(title: "Java flags", symbol: "terminal",
                     description: "For tuners only — the defaults are already good.") {
            Text("Extra flags added between the memory flags and -jar. Leave blank for defaults. Heap size comes from the Memory slider above.")
                .font(CPFont.tiny())
                .foregroundStyle(CPColor.inkFaint)

            CPEditor(text: $draft, minHeight: 72, label: "Extra Java flags").frame(height: 72)

            HStack(spacing: 8) {
                Button("Save") { save(draft) }
                    .cpButton(.primary)
                    .disabled(!dirty)
                Button("Fill Aikar's Flags") { draft = JvmArgs.aikarFlags(ramMB: server.ramMB) }
                if !draft.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button("Clear") { draft = ""; save("") }
                }
                Button(showLaunchLine ? "Hide launch command" : "Show launch command") {
                    showLaunchLine.toggle()
                }
            }

            if showLaunchLine {
                Text(JvmArgs.describeLaunch(record: server))
                    .font(CPFont.mono(11))
                    .foregroundStyle(CPColor.consoleDim)
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(CPColor.console)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            if let note {
                Text(note).font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
            }
        }
        .task(id: server.id) {
            draft = server.jvmArgs ?? ""
            saved = draft
        }
    }

    private func save(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        server.jvmArgs = trimmed.isEmpty ? nil : trimmed
        draft = trimmed
        saved = trimmed
        note = processes.isRunning(server.id) ? "Saved — restart to apply." : "Saved."
    }
}
