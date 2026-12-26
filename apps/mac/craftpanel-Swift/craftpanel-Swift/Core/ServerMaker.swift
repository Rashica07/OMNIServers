import Foundation

/// Everything the "New server" window asked, in one value.
struct CreateOrder: Sendable {
    /// The world's first settings.
    struct World: Equatable, Sendable {
        var seed = "", gamemode = "survival", difficulty = "normal", motd = ""
        var maxPlayers = 20
    }

    /// From `CreateFlow`: "paper", "gamemode", "omnihost"…
    var choice: String
    var version: String?
    var mode = CreateFlow.gameModes[0]
    var packID: String?
    var name: String
    var dir: URL
    var ramMB: UInt32
    var javaPath: String
    var world = World()
    var takenPorts: Set<UInt16> = []
    var eulaAccepted: Bool
}

/// Makes the server that was ordered: downloads, first settings, the note of who made it. Nothing here asks anything.
@MainActor
enum ServerMaker {
    static func make(_ o: CreateOrder, progress: @escaping (ProvisionProgress) -> Void) async throws -> ServerRecord {
        if CreateFlow.needsEula(o.choice) { try Eula.check(o.eulaAccepted) }
        if let why = CreateFlow.cannot(o.choice, mac: true) { throw ProvisionError.message(why) }
        let made: Created = switch o.choice {
        case "omnihost": try await omniHost(o, progress)
        case "terraria": try await GameInstaller.createTerraria(dir: o.dir, name: o.name, progress: progress)
        case "gamemode": try await gameMode(o, progress)
        case "modpack": try await modpack(o, progress)
        default: try await own(o, progress)
        }
        Attribution.stamp(serverDir: o.dir, origin: "created")
        return ServerRecord(name: o.name, path: o.dir.path, serverType: made.serverType, launchTarget: made.launchTarget,
                            mcVersion: made.mcVersion.isEmpty ? nil : made.mcVersion, javaPath: made.javaPath, ramMB: o.ramMB)
    }

    private static func own(_ o: CreateOrder, _ progress: @escaping (ProvisionProgress) -> Void) async throws -> Created {
        let made = try await Provisioner.create(spec(o), eulaAccepted: o.eulaAccepted, progress: progress)
        firstSettings(o)
        return made
    }

    /// What to download for an own type.
    static func spec(_ o: CreateOrder) throws -> CreateSpec {
        guard let loader = Loader(rawValue: o.choice), let version = o.version else { throw ProvisionError.message("Pick a version first.") }
        // Forge and NeoForge versions carry the loader's own build number in them.
        let build = loader == .forge || loader == .neoforge ? version : nil
        return CreateSpec(loader: loader, mcVersion: Provisioner.deriveMcVersion(loader: loader, versionID: version), loaderVersion: build,
                          dir: o.dir, name: o.name, ramMB: o.ramMB, javaPath: o.javaPath)
    }

    /// A free port, and what was asked about the world.
    static func firstSettings(_ o: CreateOrder) {
        Provisioner.applyStartingSettings(dir: o.dir, bedrock: false, port: Provisioner.pickFreePort(taken: o.takenPorts), seed: o.world.seed,
                                          gamemode: o.world.gamemode, difficulty: o.world.difficulty, motd: o.world.motd, maxPlayers: UInt32(o.world.maxPlayers))
    }

    private static func modpack(_ o: CreateOrder, _ progress: @escaping (ProvisionProgress) -> Void) async throws -> Created {
        guard let pack = o.packID else { throw ProvisionError.message("Pick a modpack first.") }
        return try await Modpacks.create(projectID: pack, dir: o.dir, name: o.name, ramMB: o.ramMB, javaPath: o.javaPath, takenPorts: o.takenPorts,
                                         eulaAccepted: o.eulaAccepted, progress: progress)
    }

    /// A Paper server with the plugin of the game mode, on the newest version that plugin runs on.
    private static func gameMode(_ o: CreateOrder, _ progress: @escaping (ProvisionProgress) -> Void) async throws -> Created {
        progress(ProvisionProgress(stage: "fetch", message: "Finding a Paper version…", pct: nil))
        let versions = try await Provisioner.listVersions(.paper).filter { $0.kind == "release" }
        var mc = versions.first?.id
        if let plugin = o.mode.plugin {
            progress(ProvisionProgress(stage: "check", message: "Checking which version \(o.mode.pluginName ?? plugin) runs on…", pct: nil))
            let supported = try await ModrinthClient.supportedVersions(project: plugin, loader: "paper")
            mc = versions.first { supported.contains($0.id) }?.id
            if mc == nil { throw ProvisionError.message("\(o.mode.pluginName ?? plugin) doesn't run on any Paper version yet.") }
        }
        guard let mc else { throw ProvisionError.message("Couldn't find a Paper version to install.") }
        let spec = CreateSpec(loader: .paper, mcVersion: mc, loaderVersion: nil, dir: o.dir, name: o.name, ramMB: o.ramMB, javaPath: o.javaPath)
        let made = try await Provisioner.create(spec, eulaAccepted: o.eulaAccepted, progress: progress)
        Provisioner.applyStartingSettings(dir: o.dir, bedrock: false, port: Provisioner.pickFreePort(taken: o.takenPorts),
                                          seed: nil, gamemode: nil, difficulty: nil, motd: nil, maxPlayers: nil)
        if let plugin = o.mode.plugin {
            progress(ProvisionProgress(stage: "plugin", message: "Installing \(o.mode.pluginName ?? plugin)…", pct: nil))
            _ = try await ModrinthClient.install(serverDir: o.dir, serverType: .paper, projectID: plugin, projectType: "mod", mcVersion: mc)
        }
        return made
    }

    /// Downloads the engine the first time, then writes its settings file.
    private static func omniHost(_ o: CreateOrder, _ progress: @escaping (ProvisionProgress) -> Void) async throws -> Created {
        guard !CreateFlow.holdsSomething(o.dir) else { throw ProvisionError.message("That folder isn't empty. Pick a fresh folder for a new server.") }
        let engine = try await PumpkinEngine.ensureInstalled { p in Task { @MainActor in progress(p) } }
        progress(ProvisionProgress(stage: "fix", message: "Setting it up…", pct: nil))
        try FileManager.default.createDirectory(at: o.dir, withIntermediateDirectories: true)
        let settings = PumpkinConfig.Settings(motd: o.world.motd, port: Provisioner.pickFreePort(taken: o.takenPorts) ?? 25565, maxPlayers: o.world.maxPlayers,
                                              gamemode: o.world.gamemode, difficulty: o.world.difficulty, seed: o.world.seed)
        try PumpkinConfig.render(settings).write(to: o.dir.appending(path: PumpkinConfig.fileName), atomically: true, encoding: .utf8)
        BrandingManager.installOmniHostIcon(serverDir: o.dir)
        return Created(serverType: .omnihost, launchTarget: engine.path, mcVersion: PumpkinEngine.minecraftVersion, dir: o.dir, javaPath: "")
    }
}
