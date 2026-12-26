import SwiftUI

/// What the sidebar and the Overview say about a state: one word, one colour. The colour never stands alone.
extension ServerStatus {
    var word: String { rawValue.capitalized }

    var color: Color {
        switch self {
        case .running: CPColor.ok
        case .starting, .stopping: CPColor.warn
        case .crashed: CPColor.bad
        case .stopped, .unknown: CPColor.inkGhost
        }
    }

    var tone: CPTone {
        switch self {
        case .running: .ok
        case .starting, .stopping: .warn
        case .crashed: .bad
        case .stopped, .unknown: .neutral
        }
    }

    /// Off, for whatever reason: only then can it be started.
    var isOff: Bool { self == .stopped || self == .crashed || self == .unknown }
}

/// One server as plain values, so every state can be drawn and tested without a real server.
struct ServerFacts: Equatable {
    var name: String
    /// "Paper · 1.21.1"
    var kind: String
    var memoryMB: Int
    var status: ServerStatus = .stopped
    var address = ""
    var online = 0
    /// How many may join, from the server's own settings. Nil when it has no such setting.
    var most: Int?
    var usedMB: Double?
    var cpu: Double?
    var startedAt: Date?

    var players: String { most.map { "\(online)/\($0)" } ?? "\(online)" }
    var spokenPlayers: String { "\(online)\(most.map { " of \($0)" } ?? "") player\(online == 1 && most == nil ? "" : "s") online" }

    /// Everything a row shows, as one sentence: for VoiceOver, and the tooltip of the icon sidebar.
    var spoken: String { [name, kind, status.word, status == .running ? spokenPlayers : nil].compactMap { $0 }.joined(separator: ", ") }

    /// The live values of a server. `limits` are read from its files, so the caller keeps them.
    @MainActor static func of(_ server: ServerRecord, _ runtime: ServerRuntime, limits: ServerLimits = .init()) -> ServerFacts {
        ServerFacts(name: server.name, kind: [server.serverType.label, server.mcVersion].compactMap { $0 }.joined(separator: " · "),
                    memoryMB: Int(server.ramMB), status: runtime.snapshot.status, online: runtime.online.count, most: limits.players,
                    startedAt: runtime.snapshot.startedAt)
    }
}

/// The two numbers that stand in the server's own settings file. Read when a page opens and when the state changes, not
/// each time something is drawn.
nonisolated struct ServerLimits: Equatable, Sendable {
    var port: UInt16 = 25565
    var players: Int?

    static func read(_ path: String, _ type: ServerType) -> ServerLimits {
        let dir = URL(fileURLWithPath: path)
        return ServerLimits(port: GameServers.port(dir: dir, type: type),
                            players: PumpkinConfig.read(serverDir: dir)?.maxPlayers ?? Properties.load(dir: dir).get("max-players").flatMap { Int($0) })
    }
}

/// just UI's StatusPill: the state as a word on its colour.
struct StatePill: View {
    let status: ServerStatus

    var body: some View {
        Text(status.word).font(CPFont.text(11.5, weight: .semibold)).foregroundStyle(status.tone.fg)
            .padding(.horizontal, 8).frame(height: 20)
            .background(status.tone.bg, in: CPPill)
            .overlay(CPPill.strokeBorder(status.tone == .neutral ? CPColor.line : status.tone.line, lineWidth: 1))
            .fixedSize()
    }
}
