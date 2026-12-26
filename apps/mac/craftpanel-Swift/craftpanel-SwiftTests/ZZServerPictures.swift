import XCTest
import SwiftUI
import SwiftData
@testable import craftpanel_Swift

/// Pictures of a server's page in every state, at the same sizes and under the same names as `ServerPictures` of the
/// Windows/Linux app draws them. Nothing is started: the servers only pretend.
extension ZZSnapshotRender {
    func testRenderServerPage() throws {
        defer { CPColor.palette = .dark; HealthStripPicture.sample = nil }
        HealthStripPicture.sample = PerfSample(ramMB: 2150, cpuPct: 12, tps: 20, mspt: 8.4)
        let wide = CGSize(width: 940, height: 760), small = CGSize(width: 640, height: 580)

        func shot(_ name: String, _ size: CGSize, status: ServerStatus, eula: Bool = false, chat: Bool = false) throws {
            let h = try home(3)
            let server = h.servers[1], rt = h.processes.runtime(for: server.id)
            if status != .stopped || eula {
                for text in ["[12:00:01] [Server thread/INFO]: Starting minecraft server version 1.21.1",
                             "[12:00:05] [Server thread/INFO]: Done (3.2s)! For help, type \"help\"",
                             "[12:00:09] [Server thread/INFO]: Steve joined the game", "[12:00:11] [Server thread/INFO]: Alex joined the game",
                             "[12:00:15] [Server thread/INFO]: <Steve> hello there, this is a longer message to see how it wraps in the box",
                             "[12:00:20] [Server thread/WARN]: Can't keep up! Is the server overloaded?",
                             "[12:00:21] [Server thread/ERROR]: Couldn't save the chunk"] { rt.push(.stdout, text) }
                rt.push(.system, "> say hi")
            }
            rt.pretend(status, pid: status == .stopped ? nil : getpid(), startedAt: status == .stopped ? nil : Date().addingTimeInterval(-4320))
            try render(name, pane(ServerDetailShell(server: server, pendingSection: .constant(chat ? .chat : nil), width: size.width - CPPane.inset * 2))
                .environment(h.processes).modelContainer(h.container), size: size)
        }

        for (name, palette) in [("dark", CPPalette.dark), ("light", .light)] {
            CPColor.palette = palette
            try shot("server-stopped-\(name)", wide, status: .stopped)
            try shot("server-running-\(name)", wide, status: .running)
            try shot("server-starting-\(name)", wide, status: .starting)
            try shot("server-stopping-\(name)", wide, status: .stopping)
            try shot("server-crashed-\(name)", wide, status: .crashed)
            try shot("server-running-small-\(name)", small, status: .running)
            try shot("server-stopped-small-\(name)", small, status: .stopped)
            try shot("server-chat-\(name)", wide, status: .running, chat: true)
        }
        CPColor.palette = .dark
    }
}

extension ZZSnapshotRender {
    /// Nothing on the page may be wider than its pane, even with everything showing at once.
    func testServerPageNeverWiderThanItsPane() throws {
        defer { HealthStripPicture.sample = nil }
        HealthStripPicture.sample = PerfSample(ramMB: 22528, cpuPct: 341, tps: 20, mspt: 48.6)
        for width in [623.0, 696, 896, 940] {
            let h = try home(3)
            let server = h.servers[2], rt = h.processes.runtime(for: server.id)
            for i in 0..<500 { rt.push(i < 12 ? .stderr : .stdout, "[12:00:01] [Server thread/INFO]: line \(i) with quite a few more words than would ever fit across a narrow page") }
            rt.pretend(.running, pid: getpid(), startedAt: .now, needsEULA: true, reattached: true)
            let page = ServerDetailShell(server: server, pendingSection: .constant(nil), width: width)
                .environment(h.processes).modelContainer(h.container).font(CPFont.text(13)).cpControls()
            let host = NSHostingController(rootView: page)
            let fit = host.sizeThatFits(in: CGSize(width: width, height: 700))
            XCTAssertLessThanOrEqual(fit.width, width + 0.5, "at \(width)")
        }
    }

    /// The states a picture of a running or stopped server doesn't show.
    func testRenderServerPageNotices() throws {
        defer { CPColor.palette = .dark; HealthStripPicture.sample = nil; ConsolePicture.logText = nil }
        HealthStripPicture.sample = PerfSample(ramMB: 2150, cpuPct: 12, tps: 20, mspt: 8.4)
        let small = CGSize(width: 640, height: 580), wide = CGSize(width: 940, height: 760)
        let lines = ["[12:00:01] [Server thread/INFO]: Starting minecraft server version 1.21.1",
                     "[12:00:20] [Server thread/WARN]: Can't keep up! Is the server overloaded?"]

        func shot(_ name: String, _ size: CGSize, _ index: Int = 1, set: (ServerRuntime, String) throws -> Void) throws {
            let h = try home(3)
            let server = h.servers[index], rt = h.processes.runtime(for: server.id)
            for l in lines { rt.push(.stdout, l) }
            try set(rt, server.path)
            try render(name, pane(ServerDetailShell(server: server, pendingSection: .constant(nil), width: size.width - CPPane.inset * 2))
                .environment(h.processes).modelContainer(h.container), size: size)
        }

        for (name, palette) in [("dark", CPPalette.dark), ("light", .light)] {
            CPColor.palette = palette
            try shot("notice-eula-\(name)", small) { rt, _ in rt.pretend(.crashed, needsEULA: true) }
            try shot("notice-reattached-\(name)", small) { rt, _ in rt.pretend(.running, pid: getpid(), startedAt: .now, reattached: true) }
            try shot("notice-many-\(name)", small) { rt, _ in
                rt.push(.stdout, "java.lang.OutOfMemoryError: Java heap space")
                rt.pretend(.running, pid: getpid(), startedAt: .now, reattached: true)
            }
            try shot("notice-crashbox-\(name)", wide, 0) { rt, path in
                let dir = URL(fileURLWithPath: path).appending(path: "crash-reports")
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try """
                ---- Minecraft Crash Report ----

                Time: 2026-08-30 01:23:45
                Description: Loading crashed!

                net.minecraftforge.fml.LoadingFailedException: Loading errors encountered:
                \tat com.example.coolmod.TickHandler.onTick(TickHandler.java:42) ~[coolmod-1.2.3.jar:?]
                Missing or unsupported mandatory dependencies:
                \tMod ID: 'terrablender', Requested by: 'biomesoplenty', Expected range: '[3.0,)', Actual version: '[MISSING]'

                """.write(to: dir.appending(path: "crash-2026-08-30.txt"), atomically: true, encoding: .utf8)
                rt.pretend(.crashed)
            }
            ConsolePicture.logText = lines.joined(separator: "\n")
            try shot("notice-log-stopped-\(name)", small) { _, _ in }
            try shot("notice-log-running-\(name)", small) { rt, _ in rt.pretend(.running, pid: getpid(), startedAt: .now) }
            ConsolePicture.logText = nil
        }
    }
}
