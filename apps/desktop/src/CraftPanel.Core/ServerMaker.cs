using CraftPanel.Core.Adapters;
using CraftPanel.Core.Addons;

namespace CraftPanel.Core;

/// <summary>Everything the "New server" window asked, in one value.</summary>
/// <param name="Choice">From <see cref="CreateFlow"/>: "paper", "gamemode", "omnihost"…</param>
public sealed record CreateOrder(string Choice, string? Version, CreateFlow.GameMode Mode, string? PackId, string Name, string Dir, uint RamMB, string Java,
    CreateOrder.WorldSettings World, ISet<int> TakenPorts, bool EulaAccepted)
{
    /// <summary>The world's first settings.</summary>
    public sealed record WorldSettings(string Seed = "", string Gamemode = "survival", string Difficulty = "normal", string Motd = "", int MaxPlayers = 20);
}

/// <summary>Makes the server that was ordered: downloads and first settings. Nothing here asks anything. The same as <c>ServerMaker.swift</c> in the Mac app.</summary>
public static class ServerMaker
{
    public static async Task<ServerRecord> MakeAsync(CreateOrder o, IProgress<ProvisionProgress>? progress = null, CancellationToken ct = default)
    {
        if (CreateFlow.NeedsEula(o.Choice)) Eula.Check(o.EulaAccepted);
        if (CreateFlow.Cannot(o.Choice, OperatingSystem.IsMacOS()) is { } why) throw new ProvisionException(why);
        var made = o.Choice switch
        {
            "omnihost" => await OmniHostAsync(o, progress, ct),
            "terraria" => await GameInstaller.CreateAsync(ServerType.Terraria, o.Dir, o.Name, progress, ct),
            "fivem" => await GameInstaller.CreateAsync(ServerType.FiveM, o.Dir, o.Name, progress, ct),
            "gamemode" => await GameModeAsync(o, progress, ct),
            "modpack" => await Modpacks.CreateAsync(o.PackId ?? throw new ProvisionException("Pick a modpack first."), o.Dir, o.Name, o.RamMB, o.Java, o.TakenPorts, o.EulaAccepted, progress, ct),
            _ => await OwnAsync(o, progress, ct),
        };
        return new ServerRecord { Name = o.Name, Path = o.Dir, ServerType = made.ServerType, LaunchTarget = made.LaunchTarget, McVersion = made.McVersion, JavaPath = made.JavaPath, RamMB = o.RamMB, Schedule = ScheduleConfig.For(made.ServerType) };
    }

    static async Task<Created> OwnAsync(CreateOrder o, IProgress<ProvisionProgress>? progress, CancellationToken ct)
    {
        var made = await Provisioner.CreateAsync(Spec(o), o.EulaAccepted, progress, ct);
        FirstSettings(o);
        return made;
    }

    /// <summary>What to download for an own type.</summary>
    internal static CreateSpec Spec(CreateOrder o)
    {
        if (!Enum.TryParse<Loader>(o.Choice, ignoreCase: true, out var loader) || o.Version is not { } version) throw new ProvisionException("Pick a version first.");
        // Forge and NeoForge versions carry the loader's own build number in them.
        var build = loader is Loader.Forge or Loader.NeoForge ? version : null;
        return new CreateSpec(loader, Provisioner.DeriveMcVersion(loader, version), build, o.Dir, o.Name, o.RamMB, o.Java);
    }

    /// <summary>A free port, and what was asked about the world.</summary>
    internal static void FirstSettings(CreateOrder o)
    {
        var bedrock = o.Choice == "bedrock";
        Provisioner.ApplyStartingSettings(o.Dir, bedrock, bedrock ? Provisioner.PickFreeBedrockPort(o.TakenPorts) : Provisioner.PickFreePort(o.TakenPorts),
            o.World.Seed, o.World.Gamemode, o.World.Difficulty, o.World.Motd, o.World.MaxPlayers);
    }

    /// <summary>A Paper server with the plugin of the game mode, on the newest version that plugin runs on.</summary>
    static async Task<Created> GameModeAsync(CreateOrder o, IProgress<ProvisionProgress>? progress, CancellationToken ct)
    {
        progress?.Report(new("fetch", "Finding a Paper version…", null));
        var versions = (await Provisioner.ListVersionsAsync(Loader.Paper, ct)).Where(v => v.Kind == "release").ToList();
        var mc = versions.FirstOrDefault()?.Id;
        if (o.Mode.Plugin is { } plugin)
        {
            progress?.Report(new("check", $"Checking which version {o.Mode.PluginName} runs on…", null));
            var supported = await ModrinthClient.SupportedVersionsAsync(plugin, "paper", ct);
            mc = versions.FirstOrDefault(v => supported.Contains(v.Id))?.Id ?? throw new ProvisionException($"{o.Mode.PluginName} doesn't run on any Paper version yet.");
        }
        if (mc is null) throw new ProvisionException("Couldn't find a Paper version to install.");
        var made = await Provisioner.CreateAsync(new CreateSpec(Loader.Paper, mc, null, o.Dir, o.Name, o.RamMB, o.Java), o.EulaAccepted, progress, ct);
        Provisioner.ApplyStartingSettings(o.Dir, false, Provisioner.PickFreePort(o.TakenPorts), null, null, null, null, null);
        if (o.Mode.Plugin is { } install)
        {
            progress?.Report(new("plugin", $"Installing {o.Mode.PluginName}…", null));
            await ModrinthClient.InstallAsync(o.Dir, ServerType.Paper, install, "mod", mc, ct);
        }
        return made;
    }

    static Task<Created> OmniHostAsync(CreateOrder o, IProgress<ProvisionProgress>? progress, CancellationToken ct)
    {
        var port = Provisioner.PickFreePort(o.TakenPorts) ?? throw new ProvisionException("No free port was found near 25565. Close another server and try again.");
        return OmniHostCreator.CreateAsync(o.Dir, new PumpkinConfig.Settings
        {
            Motd = o.World.Motd, Port = port, MaxPlayers = o.World.MaxPlayers, Gamemode = o.World.Gamemode, Difficulty = o.World.Difficulty, Seed = o.World.Seed,
        }, progress, ct);
    }
}
