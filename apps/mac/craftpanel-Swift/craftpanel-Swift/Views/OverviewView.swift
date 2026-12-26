import SwiftUI

/// The first page: how many servers there are and run, and a card for each. The layout's numbers are in `docs/design.md`,
/// section 7, and are the same in the Windows/Linux app.
struct OverviewView: View {
    let servers: [ServerRecord]
    var onCreated: (ServerRecord) -> Void = { _ in }
    let onOpen: (ServerRecord, ServerSection?) -> Void
    @Environment(ProcessManager.self) private var processes
    @State private var actions = ServerActions.shared
    @State var ticked: Set<UUID> = []
    @State private var lanIP: String?
    @Environment(\.accessibilityReduceMotion) private var still

    private func status(_ server: ServerRecord) -> ServerStatus { processes.runtime(for: server.id).snapshot.status }
    private var running: [ServerRecord] { servers.filter { processes.isRunning($0.id) } }
    private var crashed: [ServerRecord] { servers.filter { status($0) == .crashed } }
    /// A server that was removed meanwhile is no longer ticked, and one server alone has no box.
    private var chosen: [ServerRecord] { servers.count > 1 ? servers.filter { ticked.contains($0.id) } : [] }

    var body: some View {
        GeometryReader { g in
            ScrollView {
                if servers.isEmpty {
                    WelcomeCard(existing: servers, onCreated: onCreated).padding(24).frame(maxWidth: .infinity, minHeight: g.size.height)
                } else {
                    let side: CGFloat = g.size.width < 700 ? 24 : 32
                    page(width: min(1180, g.size.width - 2 * side))
                        .frame(maxWidth: 1180).padding(side).padding(.bottom, chosen.isEmpty ? 0 : 60)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .overlay(alignment: .bottom) {
            ZStack {
                if !chosen.isEmpty {
                    BulkBar(count: chosen.count, running: actions.running, fits: { job in chosen.contains { job.fits(status($0)) } }) { job in
                        Task { if await actions.run(job, on: chosen, in: processes), job != .backUp { ticked.removeAll() } }
                    } clear: { ticked.removeAll() }
                    .transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 14)
            .animation(still ? .linear(duration: 0.15) : CPMotion.hover, value: chosen.isEmpty)
        }
        .task { lanIP = NetworkInfo.lanIP() }
        .onChange(of: servers.count) { ticked = Set(chosen.map(\.id)) }      // so an old tick doesn't come back with the next server
    }

    private func page(width: CGFloat) -> some View {
        let rows = CPBlock.rows(servers.count, width: width, least: 260, most: 3)
        let corners = CPCorners.block(rows)
        let wide = rows.flatMap { count in Array(repeating: count == 1 && width >= 520, count: count) }
        return VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Overview").font(CPFont.display(32)).tracking(-0.96).foregroundStyle(CPColor.ink).accessibilityAddTraits(.isHeader)
                    Text("\(running.count) of \(servers.count) server\(servers.count == 1 ? "" : "s") running")
                        .font(CPFont.text(13)).foregroundStyle(CPColor.inkDim)
                }
                Spacer(minLength: 8)
                if servers.count > 1 {
                    allButton("Start all", "play", .start)
                    allButton("Stop all", "stop", .stop)
                }
            }

            if let first = crashed.first {
                CPBanner(tone: .bad, title: crashed.count == 1 ? "\(first.name) crashed" : "\(crashed.count) servers crashed",
                         message: crashed.count == 1 ? "It stopped by itself. The last lines of its console say why."
                             : "They stopped by themselves. The last lines of each console say why.") {
                    Button("See what happened") { onOpen(first, .console) }.cpButton(size: .sm)
                }
            }

            FleetTiles(servers: servers.count, running: running.count, players: running.reduce(0) { $0 + processes.runtime(for: $1.id).online.count },
                       usedMB: running.reduce(0) { $0 + Int($1.ramMB) }, totalMB: SystemRAM.totalMB, width: width)

            CPBlock(rows: rows) {
                ForEach(Array(servers.enumerated()), id: \.element.id) { i, server in
                    LiveServerCard(server: server, runtime: processes.runtime(for: server.id), lanIP: lanIP,
                                   ticked: servers.count > 1 ? ticked.contains(server.id) : nil, wide: wide[i], corners: corners[i],
                                   tick: { if ticked.contains(server.id) { ticked.remove(server.id) } else { ticked.insert(server.id) } },
                                   open: { onOpen(server, status(server) == .crashed ? .console : nil) },
                                   toggle: { processes.isRunning(server.id) ? actions.stop(server, in: processes) : actions.start(server, in: processes) })
                }
            }
        }
    }

    private func allButton(_ title: String, _ icon: String, _ job: ServerActions.Job) -> some View {
        Button(title, icon: icon) { Task { await actions.run(job, on: servers, in: processes) } }
            .cpButton(size: .sm)
            .disabled(actions.running != nil || !servers.contains { job.fits(status($0)) })
    }
}

/// Four numbers about all servers together.
struct FleetTiles: View {
    let servers: Int, running: Int, players: Int, usedMB: Int, totalMB: Int
    let width: CGFloat

    var body: some View {
        let rows = CPBlock.rows(4, width: width, least: 170, most: 4)
        let corners = CPCorners.block(rows)
        CPBlock(rows: rows) {
            tile("Servers", "\(servers)", corners[0])
            tile("Running", "\(running)", corners[1])
            tile("Players online", "\(players)", corners[2])
            tile("Memory in use", String(SystemRAM.format(mb: usedMB).dropLast(3)), corners[3]) {
                Text("of \(SystemRAM.format(mb: totalMB))").font(CPFont.text(13)).foregroundStyle(CPColor.inkDim).fixedSize()
                GeometryReader { g in
                    CPPill.fill(CPColor.surface4)
                    CPPill.fill(CPColor.ink).frame(width: usedMB == 0 ? 0 : max(6, g.size.width * min(1, Double(usedMB) / Double(max(1, totalMB)))))
                }
                .frame(height: 6).padding(.leading, 6).accessibilityHidden(true)
            }
        }
    }

    private func tile(_ label: String, _ value: String, _ corners: RectangleCornerRadii, @ViewBuilder more: () -> some View = { EmptyView() }) -> some View {
        let shape = UnevenRoundedRectangle(cornerRadii: corners, style: .circular)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label).font(CPFont.text(11, weight: .medium)).foregroundStyle(CPColor.inkFaint)
            HStack(spacing: 6) {
                Text(value).font(CPFont.display(26)).monospacedDigit().foregroundStyle(CPColor.ink).fixedSize()
                more()
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(CPColor.surface2, in: shape)
        .overlay(shape.strokeBorder(CPColor.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// What to do with the ticked servers, floating over the cards. A notice comes up just above it.
struct BulkBar: View {
    let count: Int
    var running: ServerActions.Job?
    let fits: (ServerActions.Job) -> Bool
    let run: (ServerActions.Job) -> Void
    let clear: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("\(count) selected").font(CPFont.text(14, weight: .semibold)).monospacedDigit().foregroundStyle(CPColor.ink).padding(.trailing, 8)
            ForEach(ServerActions.Job.allCases) { job in
                Button(job.rawValue) { run(job) }.cpButton(size: .sm, busy: running == job).disabled(running != nil && running != job || !fits(job))
            }
            IconButton(icon: "x", size: 32, help: "Clear the selection", action: clear)
        }
        .padding(.leading, 22).padding(.trailing, 14).frame(height: 60)
        .background(CPColor.overlay, in: CPPill)
        .background(CPPill.fill(CPColor.solid).shadow(color: .black.opacity(0.28), radius: 7, y: 6))      // on the shape, or the words would get a shadow too
        .overlay(CPPill.strokeBorder(CPColor.line, lineWidth: 1))
    }
}
