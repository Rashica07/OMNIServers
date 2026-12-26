import SwiftUI

/// "Keep it running by itself" — crash auto-restart, scheduled daily
/// start/restart, timed commands, and the backup/snapshot triggers.
/// Direct port of `AutomationSection.tsx`, backed by `Schedule`/
/// `ScheduleStore`; the actual engine lives in `Scheduler`.
struct AutomationCard: View {
    let server: ServerRecord

    @State private var sch = Schedule()
    @State private var saved = Schedule()
    @State private var busy = false
    @State private var errorText: String?
    @State private var note: String?

    private var dirty: Bool { sch != saved }

    var body: some View {
        SettingsCard(title: "Keep it running by itself", symbol: "clock",
                     description: "Auto-restart after a crash, a nightly reboot, and scheduled commands.") {
            crashRow
            timeRow("Start every day at", value: $sch.scheduledStart,
                    note: sch.scheduledStart != nil
                        ? "Only fires if it's stopped. Turn on \"Stay awake on power\" in OMNIServers settings so the Mac doesn't sleep through it."
                        : nil)
            timeRow("Restart every day at", value: $sch.dailyRestart,
                    note: sch.dailyRestart != nil ? "Players get a /say warning ~1 min before." : nil)

            CardToggleRow(label: "Back up every time the server stops", isOn: $sch.backupOnStop,
                          note: "Counts toward the keep-limit.")

            intervalBackupRow
            snapshotSection

            onStartSection
            timedCommandsSection

            HStack(spacing: 8) {
                Button(busy ? "Saving…" : (dirty ? "Save automation" : "Saved")) {
                    Task { await save() }
                }
                .cpButton(.primary, busy: busy)
                .disabled(!dirty)
                if let note { Text(note).font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint) }
            }
            if let errorText {
                Label(errorText, icon: "alert")
                    .font(CPFont.tiny()).foregroundStyle(CPColor.warn)
            }
        }
        .task(id: server.id) { reload() }
    }

    private var crashRow: some View {
        CardToggleRow(label: "Restart automatically if it crashes", isOn: $sch.restartOnCrash) {
            HStack(spacing: 8) {
                Text("Give up after")
                CPStepper(value: Binding(
                    get: { Int(sch.maxCrashRestarts == 0 ? 3 : sch.maxCrashRestarts) },
                    set: { sch.maxCrashRestarts = UInt32(max(1, min(20, $0))) }
                ), range: 1...20, label: "Crashes before giving up")
                Text("crashes in 15 minutes")
            }
        }
    }

    private func timeRow(_ label: String, value: Binding<String?>, note: String?) -> some View {
        CardToggleRow(label: label, isOn: Binding(
            get: { value.wrappedValue != nil },
            set: { value.wrappedValue = $0 ? "00:00" : nil }
        ), note: note) {
            HStack(spacing: 8) {
                Text("Time")
                CPTimeField(label: label, time: Binding(get: { value.wrappedValue ?? "00:00" }, set: { value.wrappedValue = $0 }))
            }
        }
    }

    private var intervalBackupRow: some View {
        CardToggleRow(label: "Also back up automatically", isOn: Binding(
            get: { sch.intervalBackupHours != nil },
            set: { sch.intervalBackupHours = $0 ? 6 : nil }
        )) {
            HStack(spacing: 8) {
                Text("Every")
                CPStepper(value: Binding(
                    get: { Int(sch.intervalBackupHours ?? 6) },
                    set: { sch.intervalBackupHours = UInt32(max(1, min(168, $0))) }
                ), range: 1...168, label: "Hours between backups")
                Text("hours, while it is running")
            }
        }
    }

    private var snapshotSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(CPColor.lineSoft).frame(height: 1).padding(.vertical, 2)
            CardToggleRow(label: "Take Time Machine snapshots", isOn: Binding(
                get: { sch.snapshotIntervalMins != nil },
                set: { sch.snapshotIntervalMins = $0 ? 15 : nil }
            )) {
                HStack(spacing: 8) {
                    Text("Every")
                    CPStepper(value: Binding(
                        get: { Int(sch.snapshotIntervalMins ?? 15) },
                        set: { sch.snapshotIntervalMins = UInt32(max(5, min(1440, $0))) }
                    ), range: 5...1440, step: 5, label: "Minutes between snapshots")
                    Text("minutes, while it is running")
                }
            }
            if sch.snapshotIntervalMins != nil {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Cheap, frequent rollback points — unchanged files are hard-linked, not copied. Browse and restore them from the timeline in the Backups tab.")
                        .font(CPFont.caption()).foregroundStyle(CPColor.inkFaint).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Text("Keep all from the last")
                        CPStepper(value: Binding(
                            get: { Int(sch.snapshotKeepRecentHours == 0 ? 24 : sch.snapshotKeepRecentHours) },
                            set: { sch.snapshotKeepRecentHours = UInt32(max(1, min(168, $0))) }
                        ), range: 1...168, label: "Hours to keep every snapshot")
                        Text("hours")
                    }
                    HStack(spacing: 8) {
                        Text("Then one a day for")
                        CPStepper(value: Binding(
                            get: { Int(sch.snapshotKeepDailyDays == 0 ? 30 : sch.snapshotKeepDailyDays) },
                            set: { sch.snapshotKeepDailyDays = UInt32(max(1, min(365, $0))) }
                        ), range: 1...365, label: "Days to keep one snapshot a day")
                        Text("days")
                    }
                }
                .font(CPFont.caption()).foregroundStyle(CPColor.inkDim)
            }
        }
    }

    private var onStartSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(CPColor.lineSoft).frame(height: 1).padding(.vertical, 2)
            Text("WHEN THE SERVER STARTS").font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
            let cmds = sch.onStartCommands ?? []
            ForEach(cmds.indices, id: \.self) { i in
                HStack(spacing: 6) {
                    TextField(cp: "gamerule keepInventory true", text: Binding(
                        get: { (sch.onStartCommands ?? [])[i] },
                        set: { sch.onStartCommands?[i] = $0 }))
                        .font(CPFont.mono(12))
                        .controlSize(.small)
                    IconButton(icon: "x", size: 22, help: "Remove this command") { sch.onStartCommands?.remove(at: i) }
                }
            }
            Button("Add start command", icon: "plus") { sch.onStartCommands = (sch.onStartCommands ?? []) + [""] }
                .cpButton(size: .sm)
        }
    }

    private var timedCommandsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(CPColor.lineSoft).frame(height: 1).padding(.vertical, 2)
            Text("TIMED COMMANDS").font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
            ForEach(sch.timedCommands.indices, id: \.self) { i in
                HStack(spacing: 6) {
                    CPTimeField(label: "Time of command \(i + 1)", time: Binding(
                        get: { sch.timedCommands.indices.contains(i) ? sch.timedCommands[i].at : "00:00" },
                        set: { if sch.timedCommands.indices.contains(i) { sch.timedCommands[i].at = $0 } }))
                    TextField(cp: "save-all", text: $sch.timedCommands[i].command)
                        .font(CPFont.mono(12))
                        .controlSize(.small)
                    IconButton(icon: "x", size: 22, help: "Remove this command") {
                        sch.timedCommands.remove(at: i)
                    }
                }
            }
            Button("Add command", icon: "plus") {
                sch.timedCommands.append(TimedCommand(at: "03:00", command: ""))
            }
            .cpButton(size: .sm)
        }
    }

    private func reload() {
        sch = ScheduleStore.read(server)
        saved = sch
    }

    private func save() async {
        busy = true; errorText = nil; note = nil
        defer { busy = false }
        var clean = sch
        clean.timedCommands = sch.timedCommands.filter { !$0.at.trimmingCharacters(in: .whitespaces).isEmpty && !$0.command.trimmingCharacters(in: .whitespaces).isEmpty }
        clean.onStartCommands = (sch.onStartCommands ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if let mins = clean.snapshotIntervalMins, mins > 0 {
            clean.snapshotIntervalMins = max(5, mins)
        }
        do {
            let written = try ScheduleStore.write(server, clean)
            sch = written
            saved = written
            note = "Automation saved."
        } catch {
            errorText = error.localizedDescription
        }
    }

}
