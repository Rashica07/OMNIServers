import SwiftUI

/// Runs a real `ServerDetector.detect(at:)` pass against the chosen
/// folder and lets the user confirm/name the result before it's saved.
/// Mirrors the shape of `AddServerModal.tsx`/`CreateServerModal.tsx`'s
/// confirm step on the Tauri side — evidence and warnings surfaced
/// plainly, not hidden.
struct AddServerSheet: View {
    let folder: URL
    let onAdd: (ServerRecord) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var result: DetectionResult?
    @State private var name: String = ""
    @State private var ramMB: Double = Double(AppDefaults.defaultRAMMB)
    @State private var javaPath: String = AppDefaults.defaultJavaPath
    @State private var gameNotes: [String] = []

    var body: some View {
        CPWindow(title: WindowWords.addTitle, line: WindowWords.addLine,
                 verb: found == nil && result != nil ? nil : WindowWords.addVerb, ready: found != nil, action: add) {
            if let result {
                if let found { detected(result, type: found.type, launchTarget: found.target) }
                else {
                    CPEmptyState(icon: "folder-search", title: "Nothing detected",
                                 message: result.warnings.first ?? "This doesn't look like a Minecraft server folder.")
                }
            } else {
                Text("Looking in \(folder.lastPathComponent)…").font(CPFont.caption()).foregroundStyle(CPColor.inkDim)
                CPSkeleton(rows: 2)
            }
        }
        .task {
            result = await ServerDetector.detect(at: folder)
            if name.isEmpty {
                name = folder.lastPathComponent
            }
        }
    }

    /// What was found, when it is something that can be added.
    private var found: (type: ServerType, target: String)? {
        guard let r = result, r.detected, let type = r.serverType, let target = r.launchTarget else { return nil }
        return (type, target)
    }

    private func add() {
        guard let result, let (type, launchTarget) = found else { return }
        let record = ServerRecord(
            name: name.isEmpty ? folder.lastPathComponent : name,
            path: folder.path,
            serverType: type,
            launchTarget: launchTarget,
            mcVersion: result.mcVersion,
            javaPath: type.usesJava ? javaPath : "",
            ramMB: UInt32(ramMB)
        )
        if type.isGame {
            let fix = GameServers.fix(type: type, dir: folder, name: record.name)
            gameNotes = fix.done + fix.todo.map { "To do: " + $0 }
        }
        Attribution.stamp(serverDir: folder, origin: "added")
        onAdd(record)
        dismiss()
    }

    @ViewBuilder
    private func detected(_ result: DetectionResult, type: ServerType, launchTarget: String) -> some View {
        SettingsCard(title: "Detected", symbol: "check-circle") {
            LabeledContent("Type") {
                Label(type.label, icon: "check-circle")
                    .foregroundStyle(CPColor.ok)
            }
            if let v = result.mcVersion {
                LabeledContent("Minecraft version", value: v)
            }
            LabeledContent("Launch target", value: launchTarget)

            if !result.evidence.isEmpty {
                Divider().overlay(CPColor.lineSoft).padding(.vertical, 2)
                Text("Why we think this")
                    .font(CPFont.tiny(.semibold))
                    .foregroundStyle(CPColor.inkFaint)
                ForEach(result.evidence, id: \.self) { e in
                    Text(e).font(CPFont.mono(11))
                }
            }
            ForEach(result.warnings, id: \.self) { w in
                CPBanner(tone: .warn, message: w)
            }
        }

        SettingsCard(title: "Setup", symbol: "sliders") {
            CPField(label: "Name") {
                TextField(cp: "Name", text: $name).textFieldStyle(.cp)
            }
            if type.usesJava {
                CPField(label: "Java path") {
                    TextField(cp: "Java path", text: $javaPath)
                        .font(CPFont.mono())
                        .textFieldStyle(.cp)
                }
                CPField(label: "Memory") {
                    HStack(spacing: 12) {
                        CPSlider(value: $ramMB, range: 1024...16384, step: 512, label: "Memory", format: { SystemRAM.format(mb: Int($0)) })
                        Text(SystemRAM.format(mb: Int(ramMB))).font(CPFont.body(.medium)).monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                }
            }
        }
    }
}
