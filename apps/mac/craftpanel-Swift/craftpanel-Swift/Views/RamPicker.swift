import SwiftUI

/// Memory allocation — port of Tauri's `RamSlider.tsx` plus a dynamic
/// recommendation: the number follows "how many people will play" and
/// the server kind until you drag the slider yourself; "Use
/// recommended" snaps back. The safe limit is a tick on the track.
struct RamPicker: View {
    @Binding var ramMB: Double
    let kind: RamAdvisor.Kind
    /// nil hides the players stepper (e.g. existing servers).
    var players: Binding<Int>? = nil
    /// Start following the recommendation (new servers) or not (existing).
    var followsInitially = true
    /// Whether it still follows, for a window that takes the slider away and shows it again.
    var follows: Binding<Bool>? = nil
    var otherAllocatedMB = 0
    var disabled = false

    @State private var system = SystemMemory.current()
    @State private var following: Bool?

    private var playerCount: Int { players?.wrappedValue ?? 4 }
    private var recommended: Int { RamAdvisor.recommend(kind: kind, players: playerCount, safeMaxMB: system.safeMaxMB) }
    private var maxMB: Int { max(system.totalMB, Int(ramMB), 4096) }
    private var overSafe: Bool { Int(ramMB) > system.safeMaxMB }
    private var isFollowing: Bool { follows?.wrappedValue ?? following ?? followsInitially }
    private func follow(_ on: Bool) { following = on; follows?.wrappedValue = on }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Memory for this server", icon: "memory")
                        .font(CPFont.text(11, weight: .medium))
                        .foregroundStyle(CPColor.inkFaint)
                    Text("More memory lets you run more mods and players — it doesn't make the game faster on its own.")
                        .font(CPFont.text(11)).foregroundStyle(CPColor.inkFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Text(gbNumber(Int(ramMB)))
                    .font(CPFont.display(26)).monospacedDigit()
                    .foregroundStyle(overSafe ? CPColor.warn : CPColor.ink)
                Text("GB").font(CPFont.text(12)).foregroundStyle(CPColor.inkFaint)
            }

            if let players {
                HStack {
                    Text("How many people will play?").font(CPFont.text(12)).foregroundStyle(CPColor.inkDim)
                    Spacer()
                    CPStepper(value: players, range: 1...200, label: "Players")
                }
            }

            CPSlider(value: Binding(get: { ramMB }, set: { ramMB = $0; follow(false) }),
                     range: Double(RamAdvisor.minMB)...Double(maxMB), step: 512,
                     markers: [Double(system.safeMaxMB)], label: "Memory for this server", format: { SystemRAM.format(mb: Int($0)) })
                .disabled(disabled)
                .help("The tick is \(SystemRAM.format(mb: system.safeMaxMB)) — the most this Mac can spare without starving macOS.")

            HStack(spacing: 6) {
                Text(SystemRAM.format(mb: RamAdvisor.minMB))
                Spacer()
                if overSafe {
                    Label("Over the \(SystemRAM.format(mb: system.safeMaxMB)) safe limit", icon: "alert")
                        .foregroundStyle(CPColor.warn)
                } else {
                    Text(systemLine)
                }
                Spacer()
                Text(SystemRAM.format(mb: maxMB))
            }
            .font(CPFont.text(10.5)).monospacedDigit()
            .foregroundStyle(CPColor.inkFaint)

            if kind != .bedrock {
                HStack(spacing: 8) {
                    Image(icon: "sparkle").foregroundStyle(CPColor.accentSoft)
                    Text("Recommended: **\(SystemRAM.format(mb: recommended))** for \(kind.label)\(players != nil ? " with \(playerCount) player\(playerCount == 1 ? "" : "s")" : "")")
                        .font(CPFont.text(12)).foregroundStyle(CPColor.inkDim)
                    Spacer()
                    if Int(ramMB) != recommended && !disabled {
                        Button("Use recommended") { follow(true); ramMB = Double(recommended) }
                            .cpButton(.secondary, size: .sm)
                    }
                }
            }

            ForEach(RamAdvisor.warnings(chosenMB: Int(ramMB), kind: kind, players: playerCount, system: system, otherAllocatedMB: otherAllocatedMB)) { w in
                CPBanner(tone: w.level == .serious ? .warn : .neutral, message: w.message)
            }
        }
        // At once, so the number doesn't jump a moment later. Asking for the kind of memory takes about 0.2 s.
        .onAppear { if isFollowing { ramMB = Double(recommended) } }
        .task {
            system = await SystemMemory.detailed()
            if isFollowing { ramMB = Double(recommended) }
        }
        .onChange(of: recommended) { _, new in if isFollowing { ramMB = Double(new) } }
    }

    private var systemLine: String {
        var parts = ["\(SystemRAM.format(mb: system.totalMB))\(system.memoryType.map { " \($0)" } ?? "")"]
        parts.append(system.chip.replacingOccurrences(of: "Apple ", with: ""))
        parts.append("\(SystemRAM.format(mb: system.availableMB)) free now")
        return parts.joined(separator: " · ")
    }

    private func gbNumber(_ mb: Int) -> String {
        mb % 1024 == 0 ? "\(mb / 1024)" : String(format: "%.1f", Double(mb) / 1024)
    }
}
