using System.Text.RegularExpressions;

namespace CraftPanel.Core.Adapters;

/// <summary>OMNIHost servers run on PumpkinMC (see <see cref="PumpkinEngine"/>): one native binary, no Java.</summary>
public static class OmniHostAdapter
{
    /// <summary>The folder is an OMNIHost server when it has Pumpkin's <c>pumpkin.toml</c> (or the older <c>omnihost.toml</c>).</summary>
    public static bool IsServerFolder(string dir) =>
        File.Exists(Path.Combine(dir, PumpkinConfig.FileName)) || File.Exists(Path.Combine(dir, "omnihost.toml"));

    /// <summary>The release a server runs, null for a program of its own.</summary>
    public static string? EngineTag(string launchTarget, string serverDir)
    {
        if (PumpkinEngine.TagOfBinary(launchTarget) is { } t) return t;
        // Older versions of OMNIServers stored a bare "pumpkin" when no engine was installed yet.
        if (Path.IsPathRooted(launchTarget) || launchTarget.Length > 0 && File.Exists(Path.Combine(serverDir, launchTarget))) return null;
        return OmniHostGuard.EngineForFolder(serverDir).Tag;
    }

    /// <summary>The program to run: the path stored with the server, else a file of that name in the server folder, else this same
    /// release from this computer's engine folder. Null when there is none. Never another release: that would change the world.</summary>
    public static string? ResolveBinary(string launchTarget, string serverDir, string? root = null)
    {
        if (Path.IsPathRooted(launchTarget) && File.Exists(launchTarget)) return launchTarget;
        if (launchTarget.Length > 0 && !Path.IsPathRooted(launchTarget) && File.Exists(Path.Combine(serverDir, launchTarget))) return Path.Combine(serverDir, launchTarget);
        return EngineTag(launchTarget, serverDir) is { } tag ? PumpkinEngine.InstalledBinary(tag, root) : null;
    }

    /// <summary>Shown when a server's engine file is gone.</summary>
    public static string MissingEngineReason(string launchTarget, string serverDir) =>
        EngineTag(launchTarget, serverDir) is { } tag && PumpkinEngine.ReleaseOf(tag) is { } r
            ? $"The OMNIHost engine for Minecraft {r.Minecraft} isn't on this computer. Open this server's Settings and choose Download engine."
            : $"This server's engine program is missing: {launchTarget}";

    /// <summary>Pumpkin keeps its config, world, plugins and logs in the working folder, so run it there. It reads commands (<c>stop</c>) from stdin when it isn't attached to a terminal.</summary>
    public static LaunchSpec? StartCommand(ServerConfig c, string? root = null) =>
        ResolveBinary(c.LaunchTarget, c.Path, root) is { } exe ? new LaunchSpec(exe, [], c.Path) : null;

    /// <summary>From Pumpkin's own log lines (checked against the real binary, 0.2.2+26.3-26.60).</summary>
    public static ServerStatus ParseStatus(string text)
    {
        var o = text.ToLowerInvariant();
        if (o.Contains("server is now running")) return ServerStatus.Running;
        if (o.Contains("received interrupt signal") || o.Contains("stopped accepting incoming connections") || o.Contains("stop requested")) return ServerStatus.Stopping;
        if (o.Contains("panicked at") || o.Contains("thread 'main' panicked")) return ServerStatus.Crashed;
        return ServerStatus.Unknown;
    }

    /// <summary>Everything a server folder needs before a start: a world that is safe to open, the settings OMNIServers relies on, and
    /// the icon (never replacing one the user chose). Returns lines for the console; throws, changing nothing risky, when it shouldn't start.</summary>
    public static List<string> PrepareFolder(string dir, string? engineTag)
    {
        var notes = OmniHostGuard.Check(dir, engineTag);
        PumpkinConfig.Prepare(dir, OmniHostControl.FreePort());
        InstallIcon(dir);
        if (engineTag is not null) OmniHostGuard.Stamp(Path.Combine(dir, PumpkinConfig.LevelName(dir)), engineTag);
        return notes;
    }

    /// <summary>The icon every OMNIHost server starts with: the OMNI app icon as <c>server-icon.png</c>. Never replaces an icon the user already set. Returns whether one was written.</summary>
    public static bool InstallIcon(string dir)
    {
        var dest = Path.Combine(dir, PumpkinConfig.IconFile);
        if (File.Exists(dest)) return false;
        try
        {
            using var s = typeof(OmniHostAdapter).Assembly.GetManifestResourceStream("omnihost-icon-64.png");
            if (s is null) return false;
            using var f = File.Create(dest);
            s.CopyTo(f);
            return true;
        }
        catch { return false; }
    }

    /// <summary>The Java port of an OMNIHost server, or <paramref name="fallback"/>.</summary>
    public static int Port(string dir, int fallback = 25565) => PumpkinConfig.JavaPortOf(dir) ?? fallback;
}

/// <summary>Turns the engine's console output into short lines under the OMNIHost name: <c>[12:00:00] Ready. Join on port 25565</c>. Start-up chatter, banners and engine internals are dropped; player, chat, warning and error lines are kept.</summary>
public static partial class OmniHostLog
{
    [GeneratedRegex("\u001b\\[[0-9;]*m")] private static partial Regex Ansi();
    [GeneratedRegex(@"^(\d{2}:\d{2}:\d{2})\s+(TRACE|DEBUG|INFO|WARN|ERROR)\s+(.*)$")] private static partial Regex Line();
    /// <summary>The engine's log file has no times: <c>[INFO] message</c>.</summary>
    [GeneratedRegex(@"^\[(TRACE|DEBUG|INFO|WARN|ERROR)\] ")] private static partial Regex FileLine();
    [GeneratedRegex(@"Java Edition: [^\s|]*:(\d+)")] private static partial Regex Port();
    [GeneratedRegex("pumpkin(mc)?", RegexOptions.IgnoreCase)] private static partial Regex Name();

    static readonly string[] Noise =
    [
        "donat", "discord", "report issues", "heavy development", "embedded test instance",
        "embedded context provider", "enabled dimensions", "loading minecraft:", "nethernet",
        "stopped accepting incoming", "ending player tasks", "plugins unloaded", "starting save",
        "starting worlds", "saving level", "saving chunks", "joining 1 threads", "schedule: waiting",
        "flushing", "completed worlds", "telemetry", "not a tty",
        "function(s)", "environment(s)", "joining 0 threads", "management server is listening",
        "changed because values were missing", "missing values were filled", "found existing log file", "a new version of pumpkin",
    ];

    /// <summary>Every spelling of the engine's name becomes OMNIHost.</summary>
    public static string Rename(string s) => Name().Replace(s, "OMNIHost");

    /// <summary>Null means "don't show this line".</summary>
    public static string? Simplify(string raw)
    {
        var clean = Ansi().Replace(raw, "").Trim();
        if (clean.Length == 0) return null;
        if (FileLine().Match(clean) is { Success: true } fm) return Simplify($"{DateTime.Now:HH\\:mm\\:ss} {fm.Groups[1].Value} {clean[fm.Length..]}");
        var m = Line().Match(clean);
        if (!m.Success) return Noise.Any(clean.ToLowerInvariant().Contains) ? null : Rename(clean);
        var time = m.Groups[1].Value;
        var level = m.Groups[2].Value;
        var msg = m.Groups[3].Value.Trim();
        if (level is "TRACE" or "DEBUG") return null;
        var lower = msg.ToLowerInvariant();
        if (!msg.StartsWith('<') && Noise.Any(lower.Contains)) return null;   // never hide what a player says

        string text;
        if (lower.StartsWith("starting pumpkin")) text = "Starting OMNIHost" + (msg.Split(' ').FirstOrDefault(w => w.Contains('+')) is { } tag ? $" (Minecraft {PumpkinEngine.MinecraftOf(tag)})" : "");
        else if (lower.Contains("all worlds loaded")) text = "World loaded";
        else if (lower.Contains("server is now running"))
            text = Port().Match(msg) is { Success: true } pm ? $"Ready. Join on port {pm.Groups[1].Value}" : "Ready";
        else if (lower.Contains("creating a new world")) text = "Creating a new world";
        else if (lower.Contains("received interrupt signal")) text = "Stopping…";
        else if (lower.Contains("the server has stopped")) text = "Stopped";
        else if (lower.Contains("completed save")) text = "World saved";
        else text = Rename(msg);
        return level switch { "WARN" => $"[{time}] Warning: {text}", "ERROR" => $"[{time}] Error: {text}", _ => $"[{time}] {text}" };
    }

    // ---- in plain words -------------------------------------------------------------------

    /// <summary>The disk is full, or the world couldn't be written.</summary>
    public static bool IsSaveTrouble(string raw)
    {
        var l = raw.ToLowerInvariant();
        return DiskFull(l) || l.Contains("failed to save") || l.Contains("error saving");
    }

    // The last one is Windows' own wording.
    static bool DiskFull(string l) => l.Contains("no space left") || l.Contains("not enough space");

    /// <summary>What an engine error means for the person running the server. Null when we don't know it.</summary>
    public static string? Explain(string raw)
    {
        var l = raw.ToLowerInvariant();
        bool Has(string s) => l.Contains(s);
        if (DiskFull(l)) return "Your disk is full, so the world can't be saved. Free up some space.";
        if (Has("address already in use") || Has("failed to bind") || Has("only one usage of each socket address")) return "Another program is already using this server's port. Stop the other server, or give this one another port.";
        if (Has("chunk dataversion")) return "Parts of this world were last saved by a Minecraft version OMNIHost can't read. In Minecraft, use Optimize World on it, then try again.";
        if (Has("dataversion") || Has("data version")) return "This world is from a Minecraft version this engine can't open.";
        if (Has("level.dat") || Has("world info") || Has("deserialization error")) return "This world's main file can't be read. Restore the latest backup.";
        if (Has("permission denied") || Has("access is denied") || Has("read-only file system")) return "The server isn't allowed to write in its folder. Check the folder's permissions.";
        if (Has(".toml") && (Has("pars") || Has("invalid") || Has("expected"))) return $"There is a mistake in this server's settings file ({PumpkinConfig.FileName}). Undo your last change to it, or restore a backup.";
        if (Has("out of memory") || Has("memory allocation")) return "Your computer ran out of memory.";
        if (Has("panicked at")) return "Something failed inside the engine.";
        if (Has("failed to save") || Has("error saving")) return "The world couldn't be saved.";
        return null;
    }

    /// <summary>The first thing that went wrong in a finished run's output.</summary>
    public static string? FirstError(string output)
    {
        var lines = output.Split('\n').Select(l => Ansi().Replace(l, "").Trim()).ToList();
        if (lines.Select(Explain).FirstOrDefault(e => e is not null) is { } known) return known;
        return lines.FirstOrDefault(l => l.Contains("ERROR")) is { } bad ? Rename(bad[(bad.LastIndexOf("ERROR", StringComparison.Ordinal) + 5)..].TrimStart(']', ' ')) : null;
    }
}
