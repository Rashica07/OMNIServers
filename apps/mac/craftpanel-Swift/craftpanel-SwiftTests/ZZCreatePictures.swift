import XCTest
import SwiftUI
import SwiftData
@testable import craftpanel_Swift

/// Pictures of the "New server" window in every step and state, from made-up lists: nothing is downloaded. `CreateTests`
/// of the Windows/Linux app draws the same ones under the same names.
extension ZZSnapshotRender {
    static let versions = ["26.4.1", "26.4", "26.3", "26.2", "26.1.2", "26.1.1", "1.21.11", "1.21.10", "1.21.9", "1.21.8", "1.21.7", "1.21.6"].map { VersionInfo(id: $0, kind: "release") }
        + [VersionInfo(id: "26.4-rc-2", kind: "snapshot")]
    static let packs = [("Cobblemon Official", "The official modpack of the Cobblemon mod, for Fabric."), ("Fabulously Optimized", "Beautiful graphics, speedy performance and familiar features in a simple package. 1.21.11!"),
                        ("Better MC", "The best vanilla+ pack: new bosses, new dimensions, structures, gear and much more to find in one large world that never seems to end."),
                        ("Prominence II", "An RPG with quests, classes and talents."), ("Simply Optimized", "Only what makes the game faster."), ("Adrenaline", "Fast and light.")]
        .enumerated().map { Modpacks.Hit(projectID: "p\($0.offset)", title: $0.element.0, description: $0.element.1, iconURL: nil, downloads: 1000) }

    /// A Mac with 16 GB, a scratch folder, and lists that are already there.
    func outside(_ make: @escaping @MainActor (CreateOrder, @escaping (ProvisionProgress) -> Void) async throws -> ServerRecord = { _, _ in try await Task.sleep(for: .seconds(60)); throw CancellationError() }) -> CreateModel.Outside {
        .init(versions: { _ in Self.versions }, packs: { _ in Self.packs }, make: make,
              permission: CreatePermission(defaults: TunnelPermission.scratchDefaults("omni.tests.pictures")),
              memory: { SystemMemory(totalMB: 16384, availableMB: 9000, memoryType: nil, chip: "M1", cores: 8) },
              folder: URL(fileURLWithPath: NSHomeDirectory()).appending(path: "Documents/CraftPanel Servers"))
    }

    private func shoot(_ name: String, _ model: CreateModel, size: CGSize = CGSize(width: 700, height: 720)) throws {
        let container = try ModelContainer(for: ServerRecord.self, MetricSample.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        keptContainers.append(container)
        try render(name, CreateServerWizard(model) { _ in }.environment(ProcessManager()).modelContainer(container), size: size)
    }

    func testRenderCreate() async throws {
        defer { CPColor.palette = .dark }
        for (look, palette) in [("dark", CPPalette.dark), ("light", .light)] {
            CPColor.palette = palette
            func at(_ choice: String, _ setUp: (CreateModel) async -> Void = { _ in }) async -> CreateModel {
                let m = CreateModel(outside: outside()); m.choose(choice); await setUp(m); return m
            }
            try shoot("create-type-\(look)", await at("paper"))
            try shoot("create-type-fabric-\(look)", await at("fabric"))
            let small = CGSize(width: 560, height: 520)
            try shoot("create-type-small-\(look)", await at("omnihost"), size: small)
            let version = await at("paper") { $0.next(); await $0.loadVersions() }
            try shoot("create-version-\(look)", version)
            version.versionQuery = "zz"
            try shoot("create-version-none-\(look)", version)
            let broken = CreateModel(outside: { var o = outside(); o.versions = { _ in throw URLError(.notConnectedToInternet) }; return o }())
            broken.next(); await broken.loadVersions(again: true)
            try shoot("create-version-error-\(look)", broken)
            let mode = await at("gamemode") { $0.next(); $0.choose(CreateFlow.gameModes[1]) }
            try shoot("create-mode-\(look)", mode)
            let pack = await at("modpack") { $0.next(); await $0.searchPacks(); $0.choose(Self.packs[1]) }
            try shoot("create-pack-\(look)", pack)
            let setup = await at("paper") { $0.next(); await $0.loadVersions(); $0.next() }
            try shoot("create-setup-\(look)", setup)
            try shoot("create-setup-small-\(look)", setup, size: small)
            setup.eula = true
            try shoot("create-setup-ticked-\(look)", setup, size: CGSize(width: 700, height: 1250))
            let omni = await at("omnihost") { $0.next() }
            try shoot("create-setup-omnihost-\(look)", omni)
            let failed = CreateModel(outside: outside { _, _ in throw ProvisionError.message("The internet connection was lost while Minecraft was downloading.") })
            failed.next(); await failed.loadVersions(); failed.next(); failed.eula = true; await failed.make()
            try shoot("create-failed-\(look)", failed)
            let working = CreateModel(outside: outside { _, p in p(.init(stage: "d", message: "Downloading Paper 26.4.1…", pct: 42)); try await Task.sleep(for: .seconds(60)); throw CancellationError() })
            working.next(); await working.loadVersions(); working.next(); working.eula = true
            let job = Task { await working.make() }
            try await Task.sleep(for: .milliseconds(100))
            try shoot("create-working-\(look)", working)
            job.cancel()
            try render("create-download-\(look)", DownloadQuestionView(java: true) { _ in }, size: CGSize(width: 400, height: 340))
            try render("welcome-\(look)", pane(WelcomeCard()), size: CGSize(width: 560, height: 700))
        }
    }
}
