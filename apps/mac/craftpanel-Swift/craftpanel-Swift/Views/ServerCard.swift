import SwiftUI

/// One server as a card: its state, live numbers while it runs, and what you can do with it. Clicking the card opens the
/// server too, but that is only a shortcut for the mouse; the button does the same.
struct ServerCard: View {
    let facts: ServerFacts
    /// Nil: no box to tick (there is only one server).
    var ticked: Bool?
    /// Alone in its row: the buttons stand at the top right.
    var wide = false
    var corners = RectangleCornerRadii(topLeading: 24, bottomLeading: 24, bottomTrailing: 24, topTrailing: 24)
    var now = Date()
    var tick: () -> Void = {}
    var open: () -> Void = {}
    var toggle: () -> Void = {}
    @State private var hovering = false

    var body: some View {
        let shape = UnevenRoundedRectangle(cornerRadii: corners, style: .circular)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    if let ticked {
                        Toggle("Select \(facts.name)", isOn: Binding(get: { ticked }, set: { _ in tick() })).toggleStyle(.cpCheck).labelsHidden()
                    }
                    StatusMarker(color: facts.status.color, lit: facts.status == .running, size: 9)
                    Text(facts.name).font(CPFont.text(16, weight: .bold)).foregroundStyle(CPColor.ink).lineLimit(1).help(facts.name)
                    Spacer(minLength: 0)
                    StatePill(status: facts.status)
                    if wide { buttons.padding(.leading, 6) }
                }
                Text("\(facts.kind) · \(SystemRAM.format(mb: facts.memoryMB))").font(CPFont.text(12)).foregroundStyle(CPColor.inkFaint).lineLimit(1)
            }
            if !facts.status.isOff {
                Text(facts.address).font(CPFont.mono(12)).foregroundStyle(CPColor.inkDim).lineLimit(1).textSelection(.enabled)
                HStack(spacing: 0) {
                    number("Players", facts.players)
                    number("Memory", facts.usedMB.map { SystemRAM.format(mb: Int($0)) } ?? "—")
                    number("CPU", facts.cpu.map { String(format: "%.0f%%", $0) } ?? "—")
                    number("Uptime", PerformanceChart.uptime(since: facts.startedAt, now: now))
                }
            }
            if !wide {
                Spacer(minLength: 0)
                buttons
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ticked == true ? CPColor.surface4 : hovering ? CPColor.surface3 : CPColor.surface2, in: shape)
        .overlay(shape.strokeBorder(ticked == true || hovering ? CPColor.lineStrong : CPColor.line, lineWidth: 1))
        .contentShape(shape)
        .onTapGesture(perform: open)
        .onHover { hovering = $0 }
        .animation(CPMotion.hover, value: hovering)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(facts.spoken)
    }

    @ViewBuilder
    private var buttons: some View {
        HStack(spacing: 8) {
            if facts.status.isOff {
                Button("Start", icon: "play", action: toggle).cpButton(.primary, size: .sm, block: !wide)
            } else {
                let stopping = facts.status == .stopping
                Button(action: toggle) { if stopping { Text("Stopping…") } else { Label("Stop", icon: "stop") } }.cpButton(size: .sm, block: !wide, busy: stopping)
            }
            Button(facts.status == .crashed ? "See why" : "Open", action: open).cpButton(size: .sm, block: !wide)
        }
    }

    private func number(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(CPFont.text(11)).foregroundStyle(CPColor.inkFaint)
            Text(value).font(CPFont.text(13, weight: .medium)).monospacedDigit().foregroundStyle(CPColor.ink).minimumScaleFactor(0.8)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A card with the live values of its server.
struct LiveServerCard: View {
    let server: ServerRecord
    let runtime: ServerRuntime
    let lanIP: String?
    let ticked: Bool?
    let wide: Bool
    let corners: RectangleCornerRadii
    let tick: () -> Void
    let open: () -> Void
    let toggle: () -> Void
    @State private var limits = ServerLimits()
    @State private var sample: (ramMB: UInt32?, cpuPct: Double?)?
    @State private var now = Date()

    private var facts: ServerFacts {
        var f = ServerFacts.of(server, runtime, limits: limits)
        f.address = LaunchInfo.address(lanIP: lanIP, port: limits.port)
        f.usedMB = sample?.ramMB.map(Double.init)
        f.cpu = sample?.cpuPct
        return f
    }

    var body: some View {
        ServerCard(facts: facts, ticked: ticked, wide: wide, corners: corners, now: now, tick: tick, open: open, toggle: toggle)
            .task(id: runtime.snapshot.status) { limits = .read(server.path, server.serverType) }
            .task(id: runtime.snapshot.pid) {
                sample = nil
                while let pid = runtime.snapshot.pid, !Task.isCancelled {
                    sample = PerfSampler.processSample(pid: pid)
                    now = Date()
                    try? await Task.sleep(for: .seconds(3))
                }
            }
    }
}
