namespace CraftPanel.Core;

/// <summary>
/// What can be made in the "New server" window, in which steps, and what is still missing: plain values, so every way
/// through the window can be tested (docs/design.md, section 7). <c>CreateFlow.swift</c> in the Mac app has the same choices,
/// words and rules; a test reads that file and compares them.
/// </summary>
public static class CreateFlow
{
    public enum Step { Type, Version, Mode, Pack, Setup, Working }

    /// <param name="Speed">1 to 5, only for Minecraft types: then the card also says whether it takes plugins and mods.</param>
    public sealed record Choice(string Id, string Name, string Icon, string Blurb, string? Tag = null, int Speed = 0, bool Plugins = false, bool Mods = false);

    // ---- the choices ------------------------------------------------------------------------

    public static readonly Choice[] Minecraft =
    [
        new("omnihost", "OMNIHost", "zap", $"A fast server on the PumpkinMC engine, for Minecraft {Adapters.PumpkinEngine.MinecraftVersion}. It needs no Java and little memory. Good for lobbies and creative: mobs and more aren't finished, and mods don't run on it.", Tag: "Experimental"),
        new("paper", "Paper", "plug", "Fast, and it runs plugins. The best pick for most groups of friends.", Tag: "Recommended", Speed: 5, Plugins: true),
        new("vanilla", "Vanilla", "cube", "Minecraft exactly as Mojang makes it.", Speed: 3),
        new("fabric", "Fabric", "layers", "Light, and quick to support a new Minecraft version.", Speed: 4, Mods: true),
        new("neoforge", "NeoForge", "wrench", "For large, modern mod packs, from Minecraft 1.20.2 on.", Speed: 3, Mods: true),
        new("forge", "Forge", "pickaxe", "The classic for mods, with the most for older versions.", Speed: 3, Mods: true),
        new("bedrock", "Bedrock", "smartphone", "For players on phones, consoles and Windows.", Speed: 4),
    ];
    public static readonly Choice[] ReadyMade =
    [
        new("gamemode", "Game mode", "swords", "Skyblock, Bedwars or survival with friends, with the plugin already in it."),
        new("modpack", "Modpack", "package", "Pick one from Modrinth. OMNIServers downloads the mods and sets them up."),
    ];
    public static readonly Choice[] OtherGames =
    [
        new("terraria", "Terraria", "sun", "The sandbox adventure. The server makes its own world."),
        new("fivem", "FiveM", "map", "GTA V multiplayer. You need your own free licence key."),
    ];
    /// <summary>The groups of the first step, and how their cards stand: one, then two beside each other…</summary>
    public static readonly (string Title, Choice[] Choices, int[] Rows)[] Groups = [("Minecraft", Minecraft, [1, 2, 2, 2]), ("Ready-made", ReadyMade, [2]), ("Other games", OtherGames, [2])];

    public sealed record GameMode(string Id, string Name, string Icon, string Blurb, string? Plugin = null, string? PluginName = null, bool Minigame = false);
    public static readonly GameMode[] GameModes =
    [
        new("smp", "Survival", "users", "Plain survival with friends. Nothing added."),
        new("skyblock", "Skyblock", "cloud", "Start on one block that comes back each time you break it. With OneBlock.", Plugin: "oneblock_bukkit", PluginName: "OneBlock", Minigame: true),
        new("bedwars", "Bedwars", "swords", "Teams protect their beds. With BedWars1058. You set up the arena in the game.", Plugin: "bedwars1058", PluginName: "BedWars1058", Minigame: true),
        new("essentials", "Survival with extras", "sliders", "Survival with /home, /tpa and kits. With EssentialsX.", Plugin: "essentialsx", PluginName: "EssentialsX"),
    ];

    public static Choice Get(string id) => Minecraft.Concat(ReadyMade).Concat(OtherGames).FirstOrDefault(c => c.Id == id) ?? Minecraft[1];

    // ---- rules ------------------------------------------------------------------------------

    /// <summary>Why this computer can't run it, or null when it can.</summary>
    public static string? Cannot(string id, bool mac) => !mac ? null : id switch
    {
        "bedrock" => "Mojang makes no Bedrock server for the Mac.",
        "fivem" => "Its server only runs on Windows and Linux.",
        _ => null,
    };

    public static Step[] Steps(string id) => id switch
    {
        "omnihost" or "terraria" or "fivem" => [Step.Type, Step.Setup],
        "gamemode" => [Step.Type, Step.Mode, Step.Setup],
        "modpack" => [Step.Type, Step.Pack, Step.Setup],
        _ => [Step.Type, Step.Version, Step.Setup],
    };

    /// <summary>Everything made from Mojang's own files.</summary>
    public static bool NeedsEula(string id) => id is not ("omnihost" or "terraria" or "fivem");
    /// <summary>The ones that run on Java. Only there a memory limit does something.</summary>
    public static bool NeedsJava(string id) => NeedsEula(id) && id != "bedrock";
    /// <summary>Seed, game mode and so on: a game mode and a modpack bring their own.</summary>
    public static bool HasWorldSettings(string id) => id is not ("gamemode" or "modpack" or "terraria" or "fivem");

    /// <summary>What the step bar says while Next can't be pressed.</summary>
    public static string? Missing(Step step, bool picked, bool loading, string name, bool eula, string id) => step switch
    {
        Step.Version => picked ? null : loading ? "Loading versions…" : "Pick a version",
        Step.Pack => picked ? null : loading ? "Searching…" : "Pick a modpack",
        Step.Setup => string.IsNullOrWhiteSpace(name) ? "Give it a name" : NeedsEula(id) && !eula ? "Accept the EULA first" : null,
        _ => null,
    };

    /// <summary>The name until somebody types one.</summary>
    public static string Name(string id, GameMode mode, string? pack) => id switch
    {
        "gamemode" => $"My {mode.Name} Server",
        "modpack" => pack ?? "My Modpack Server",
        _ => $"My {Get(id).Name} Server",
    };

    /// <summary>
    /// A folder that is still free: letters, digits, "-" and "_" of the name, then "-2", "-3"… Every way to make a server uses
    /// it, so a second try after an error never meets the half-filled folder of the first.
    /// </summary>
    public static string Folder(string name, string parent, Func<string, bool>? taken = null)
    {
        taken ??= HoldsSomething;
        var words = new string([.. name.Select(c => char.IsLetterOrDigit(c) || c is '-' or '_' ? c : ' ')]).Split(' ', StringSplitOptions.RemoveEmptyEntries);
        var start = Path.Combine(parent, words.Length == 0 ? "server" : string.Join('-', words));
        var dir = start;
        for (var n = 2; taken(dir); n++) dir = $"{start}-{n}";
        return dir;
    }

    public static bool HoldsSomething(string path) => File.Exists(path) || Directory.Exists(path) && Directory.EnumerateFileSystemEntries(path).Any();

    // ---- words ------------------------------------------------------------------------------

    public static string Title(Step step, string id, GameMode mode, string name) => step switch
    {
        Step.Type => "What kind of server?",
        Step.Version => $"Pick a {Get(id).Name} version",
        Step.Mode => "Pick a game mode",
        Step.Pack => "Pick a modpack",
        Step.Setup => id == "modpack" ? "Set up the modpack" : $"Set up your {(id == "gamemode" ? mode.Name : Get(id).Name)} server",
        _ => $"Setting up {name}",
    };
    public static string Hint(Step step) => step switch
    {
        Step.Type => "Not sure? Paper is right for most groups of friends.",
        Step.Version => "The newest is usually right. Your friends need the same version.",
        Step.Mode => "A ready-made Paper server. The plugin is installed for you.",
        Step.Pack => "From Modrinth. The mods and the right loader come with it.",
        Step.Setup => "You can change most of this later.",
        _ => "This can take a few minutes the first time. Keep this window open.",
    };
    public const string EulaText = "I accept Minecraft's EULA";
    public const string EulaHint = "The licence of Mojang, who make Minecraft. The server can't run without it.";
}

/// <summary>"May OMNIServers download a server and run it here?", asked once, when somebody makes their first server. The same as in the Mac app.</summary>
public static class CreatePermission
{
    /// <summary>Whoever already has a server has seen what that means.</summary>
    public static bool MustAsk(bool hasServers, bool allowed) => !hasServers && !allowed;
    /// <summary>The remembered "Allow".</summary>
    public static bool Allowed(AppSettings settings) => settings.CreateAllowed;
    /// <summary>What Settings, Privacy says about the question: the Mac app's words.</summary>
    public static string Status(bool allowed, bool hasServers) =>
        allowed ? "You allowed this." : hasServers ? "Not asked: you already had a server." : "Asked when you make your first server.";

    public const string Title = "Download and run a server on this computer?";
    public static string Message(bool java) =>
        (java ? "OMNIServers downloads the server, and Java if it is missing, and runs them here. " : "OMNIServers downloads the server and runs it here. ")
        + "Friends on your network can join while it is on. You are asked only once.";
    public const string Refused = "Nothing was downloaded or created. Press the button again if you change your mind.";
}
