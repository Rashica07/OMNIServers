import CoreGraphics
import Foundation

/// What can be made in the "New server" window, in which steps, and what is still missing: plain values, so every way
/// through the window can be tested (docs/design.md, section 7). `CreateFlow.cs` in the Windows/Linux app has the same
/// choices, words and rules; a test there reads this file and compares them.
nonisolated enum CreateFlow {
    enum Step: Equatable, Sendable { case type, version, mode, pack, setup, working }

    struct Choice: Identifiable, Equatable, Sendable {
        let id: String, name: String, icon: String, blurb: String
        var tag: String?
        /// 1 to 5, only for Minecraft types: then the card also says whether it takes plugins and mods.
        var speed: Int?
        var plugins = false, mods = false
    }

    // MARK: The choices

    static let minecraft: [Choice] = [
        Choice(id: "omnihost", name: "OMNIHost", icon: "zap", blurb: "A fast server on the PumpkinMC engine, for Minecraft \(PumpkinEngine.minecraftVersion). It needs no Java and little memory. Good for lobbies and creative: mobs and more aren't finished, and mods don't run on it.", tag: "Experimental"),
        Choice(id: "paper", name: "Paper", icon: "plug", blurb: "Fast, and it runs plugins. The best pick for most groups of friends.", tag: "Recommended", speed: 5, plugins: true),
        Choice(id: "vanilla", name: "Vanilla", icon: "cube", blurb: "Minecraft exactly as Mojang makes it.", speed: 3),
        Choice(id: "fabric", name: "Fabric", icon: "layers", blurb: "Light, and quick to support a new Minecraft version.", speed: 4, mods: true),
        Choice(id: "neoforge", name: "NeoForge", icon: "wrench", blurb: "For large, modern mod packs, from Minecraft 1.20.2 on.", speed: 3, mods: true),
        Choice(id: "forge", name: "Forge", icon: "pickaxe", blurb: "The classic for mods, with the most for older versions.", speed: 3, mods: true),
        Choice(id: "bedrock", name: "Bedrock", icon: "smartphone", blurb: "For players on phones, consoles and Windows.", speed: 4),
    ]
    static let readyMade: [Choice] = [
        Choice(id: "gamemode", name: "Game mode", icon: "swords", blurb: "Skyblock, Bedwars or survival with friends, with the plugin already in it."),
        Choice(id: "modpack", name: "Modpack", icon: "package", blurb: "Pick one from Modrinth. OMNIServers downloads the mods and sets them up."),
    ]
    static let otherGames: [Choice] = [
        Choice(id: "terraria", name: "Terraria", icon: "sun", blurb: "The sandbox adventure. The server makes its own world."),
        Choice(id: "fivem", name: "FiveM", icon: "map", blurb: "GTA V multiplayer. You need your own free licence key."),
    ]
    static let groups: [(title: String, choices: [Choice], rows: [Int])] = [
        ("Minecraft", minecraft, [1, 2, 2, 2]), ("Ready-made", readyMade, [2]), ("Other games", otherGames, [2]),
    ]

    struct GameMode: Identifiable, Equatable, Sendable {
        let id: String, name: String, icon: String, blurb: String
        var plugin: String?, pluginName: String?
        var minigame = false
    }
    static let gameModes: [GameMode] = [
        GameMode(id: "smp", name: "Survival", icon: "users", blurb: "Plain survival with friends. Nothing added."),
        GameMode(id: "skyblock", name: "Skyblock", icon: "cloud", blurb: "Start on one block that comes back each time you break it. With OneBlock.", plugin: "oneblock_bukkit", pluginName: "OneBlock", minigame: true),
        GameMode(id: "bedwars", name: "Bedwars", icon: "swords", blurb: "Teams protect their beds. With BedWars1058. You set up the arena in the game.", plugin: "bedwars1058", pluginName: "BedWars1058", minigame: true),
        GameMode(id: "essentials", name: "Survival with extras", icon: "sliders", blurb: "Survival with /home, /tpa and kits. With EssentialsX.", plugin: "essentialsx", pluginName: "EssentialsX"),
    ]

    static func choice(_ id: String) -> Choice { (minecraft + readyMade + otherGames).first { $0.id == id } ?? minecraft[1] }

    // MARK: Rules

    /// Why this computer can't run it, or nil when it can.
    static func cannot(_ id: String, mac: Bool) -> String? {
        guard mac else { return nil }
        return switch id {
        case "bedrock": "Mojang makes no Bedrock server for the Mac."
        case "fivem": "Its server only runs on Windows and Linux."
        default: nil
        }
    }

    static func steps(_ id: String) -> [Step] {
        switch id {
        case "omnihost", "terraria", "fivem": [.type, .setup]
        case "gamemode": [.type, .mode, .setup]
        case "modpack": [.type, .pack, .setup]
        default: [.type, .version, .setup]
        }
    }

    /// Everything made from Mojang's own files.
    static func needsEula(_ id: String) -> Bool { !["omnihost", "terraria", "fivem"].contains(id) }
    /// The ones that run on Java. Only there a memory limit does something.
    static func needsJava(_ id: String) -> Bool { needsEula(id) && id != "bedrock" }
    /// Seed, game mode and so on: a game mode and a modpack bring their own.
    static func hasWorldSettings(_ id: String) -> Bool { !["gamemode", "modpack", "terraria", "fivem"].contains(id) }

    /// What the step bar says while Next can't be pressed.
    static func missing(_ step: Step, picked: Bool, loading: Bool, name: String, eula: Bool, id: String) -> String? {
        switch step {
        case .type, .mode, .working: nil
        case .version: picked ? nil : loading ? "Loading versions…" : "Pick a version"
        case .pack: picked ? nil : loading ? "Searching…" : "Pick a modpack"
        case .setup:
            name.trimmingCharacters(in: .whitespaces).isEmpty ? "Give it a name" : needsEula(id) && !eula ? "Accept the EULA first" : nil
        }
    }

    /// The name until somebody types one.
    static func name(_ id: String, mode: GameMode, pack: String?) -> String {
        switch id {
        case "gamemode": "My \(mode.name) Server"
        case "modpack": pack ?? "My Modpack Server"
        default: "My \(choice(id).name) Server"
        }
    }

    /// A folder that is still free: letters, digits, "-" and "_" of the name, then "-2", "-3"… Every way to make a server
    /// uses it, so a second try after an error never meets the half-filled folder of the first.
    static func folder(_ name: String, in parent: URL, taken: (URL) -> Bool = holdsSomething) -> URL {
        let words = name.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : " " }.split(separator: " ")
        let base = words.isEmpty ? "server" : words.map { String($0) }.joined(separator: "-")
        var dir = parent.appending(path: base), n = 2
        while taken(dir) { dir = parent.appending(path: "\(base)-\(n)"); n += 1 }
        return dir
    }

    static func holdsSomething(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return false }
        return !isDir.boolValue || !((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).isEmpty
    }

    /// Where servers go when nobody chooses: only the path. The folder itself is made with the first server.
    static var serversFolder: URL {
        URL.documentsDirectory.appending(path: "CraftPanel Servers")
    }

    // MARK: Words

    static func title(_ step: Step, id: String, mode: GameMode, name: String) -> String {
        switch step {
        case .type: "What kind of server?"
        case .version: "Pick a \(choice(id).name) version"
        case .mode: "Pick a game mode"
        case .pack: "Pick a modpack"
        case .setup: id == "modpack" ? "Set up the modpack" : "Set up your \(id == "gamemode" ? mode.name : choice(id).name) server"
        case .working: "Setting up \(name)"
        }
    }
    static func hint(_ step: Step) -> String {
        switch step {
        case .type: "Not sure? Paper is right for most groups of friends."
        case .version: "The newest is usually right. Your friends need the same version."
        case .mode: "A ready-made Paper server. The plugin is installed for you."
        case .pack: "From Modrinth. The mods and the right loader come with it."
        case .setup: "You can change most of this later."
        case .working: "This can take a few minutes the first time. Keep this window open."
        }
    }
    static let eula = "I accept Minecraft's EULA"
    static let eulaHint = "The licence of Mojang, who make Minecraft. The server can't run without it."
}

/// "May OMNIServers download a server and run it here?", asked once, when somebody makes their first server.
@MainActor
final class CreatePermission {
    /// Tests never read or change the answer saved on this Mac.
    static let shared = CreatePermission(defaults: isRunningUnitTests ? TunnelPermission.scratchDefaults("omni.tests.create") : .standard)
    private let defaults: UserDefaults
    private static let key = "cp.create.allowed"

    init(defaults: UserDefaults) { self.defaults = defaults }

    /// Whoever already has a server has seen what that means.
    func mustAsk(hasServers: Bool) -> Bool { !hasServers && !defaults.bool(forKey: Self.key) }
    func allow() { defaults.set(true, forKey: Self.key) }
    var allowed: Bool { defaults.bool(forKey: Self.key) }
    /// What the Privacy page says about this answer.
    nonisolated static func status(allowed: Bool, hasServers: Bool) -> String {
        if allowed { return "You allowed this." }
        return hasServers ? "Not asked: you already had a server." : "Asked when you make your first server."
    }

    nonisolated static let title = "Download and run a server on this computer?"
    nonisolated static func message(java: Bool) -> String {
        (java ? "OMNIServers downloads the server, and Java if it is missing, and runs them here. " : "OMNIServers downloads the server and runs it here. ")
            + "Friends on your network can join while it is on. You are asked only once."
    }
    nonisolated static let refused = "Nothing was downloaded or created. Press the button again if you change your mind."
}
