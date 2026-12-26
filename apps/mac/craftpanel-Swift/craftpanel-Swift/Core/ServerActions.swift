import Foundation
import Observation

/// Starting, stopping and backing up from the sidebar and the Overview. One place, so every button there says when it
/// didn't work, and asks the same question when another computer is already running a shared server.
@MainActor @Observable
final class ServerActions {
    static let shared = ServerActions()

    /// A shared server that runs on another computer: starting it here too can damage the world, so it is asked first.
    struct Conflict {
        let server: ServerRecord
        let message: String
    }

    enum Job: String, CaseIterable, Identifiable {
        case start = "Start", stop = "Stop", backUp = "Back up"
        var id: String { rawValue }

        /// Whether it makes sense for a server in this state.
        nonisolated func fits(_ status: ServerStatus) -> Bool {
            switch self {
            case .start: status == .stopped || status == .crashed || status == .unknown
            case .stop: status == .starting || status == .running
            case .backUp: true
            }
        }
    }

    var conflict: Conflict?
    /// What is being done to several servers at once.
    private(set) var running: Job?

    func start(_ server: ServerRecord, in processes: ProcessManager, force: Bool = false) {
        do {
            try processes.start(server, force: force)
        } catch RconServiceError.message(let message) where message.hasPrefix("In use on") && !force {
            conflict = Conflict(server: server, message: message)
        } catch {
            processes.runtime(for: server.id).push(.system, error.localizedDescription)
            Toasts.shared.error("Couldn't start \(server.name)", detail: error.localizedDescription)
        }
    }

    func stop(_ server: ServerRecord, in processes: ProcessManager) {
        do { try processes.stop(server.id) } catch { Toasts.shared.error("Couldn't stop \(server.name)", detail: error.localizedDescription) }
    }

    /// Does a job to every server it fits, and says once how it went. True when nothing failed.
    @discardableResult
    func run(_ job: Job, on servers: [ServerRecord], in processes: ProcessManager) async -> Bool {
        guard running == nil else { return false }
        running = job
        defer { running = nil }
        var done = 0, failed: [String] = []
        for server in servers where job.fits(processes.runtime(for: server.id).snapshot.status) {
            do {
                switch job {
                case .start: try processes.start(server)
                case .stop: try processes.stop(server.id)
                case .backUp:
                    let dir = URL(fileURLWithPath: server.path)
                    try await processes.withSavesPaused(server.id) {
                        try await Task.detached(priority: .userInitiated) {
                            _ = try BackupManager.backupNow(dir: dir, label: "bulk", trigger: "manual") { _ in }
                            BackupManager.applyRetention(dir: dir)
                        }.value
                    }
                }
                done += 1
            } catch {
                processes.runtime(for: server.id).push(.system, error.localizedDescription)
                failed.append("\(server.name): \(error.localizedDescription)")
            }
        }
        guard done + failed.count > 0 else { return true }
        let said = Self.summary(job, done: done, failed: failed)
        if failed.isEmpty { Toasts.shared.show(said.title, symbol: job == .backUp ? "archive" : job == .start ? "play" : "stop") }
        else { Toasts.shared.error(said.title, detail: said.detail) }
        return failed.isEmpty
    }

    nonisolated static func summary(_ job: Job, done: Int, failed: [String]) -> (title: String, detail: String) {
        func servers(_ n: Int) -> String { "\(n) server\(n == 1 ? "" : "s")" }
        guard failed.isEmpty else {
            let not = switch job { case .start: "didn't start"; case .stop: "didn't stop"; case .backUp: failed.count == 1 ? "wasn't backed up" : "weren't backed up" }
            return ("\(failed.count) of \(servers(done + failed.count)) \(not)", failed.joined(separator: "\n"))
        }
        return switch job {
        case .start: ("Starting \(servers(done))", "")
        case .stop: ("Stopping \(servers(done))", "")
        case .backUp: ("\(servers(done)) backed up", "")
        }
    }
}
