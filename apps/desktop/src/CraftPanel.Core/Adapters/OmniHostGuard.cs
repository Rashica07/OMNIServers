using System.IO.Compression;
using System.Text;
using CraftPanel.Core.Backups;

namespace CraftPanel.Core.Adapters;

/// <summary>
/// Looks after an OMNIHost server's world: checks before every start, puts a spare copy back when the main world file is
/// broken, and keeps damaged map files instead of letting the engine write over them. The same as <c>OmniHostGuard.swift</c>.
/// </summary>
public static class OmniHostGuard
{
    /// <summary>Below this much free space a start is refused: the engine can't save on a full disk, and says so too late.</summary>
    public const long MinimumFreeBytes = 500_000_000;
    public const string DamagedDir = "omnihost-damaged";

    static ProvisionException DiskFull(long free) => new($"Your disk is almost full ({OmniHostTransfer.Format(free)} free). The server couldn't save the world, so OMNIServers didn't start it. Free up some space, then try again.");
    static ProvisionException WorldFileBroken() => new("This world's main file (level.dat) is damaged, and so is its spare copy. Open Backups and restore the latest backup. Nothing was changed.");
    static ProvisionException NeedsUpdate(string from, string to) => new($"This world is still on Minecraft {from}, and this server is on {to}. Open Settings and choose Update world: OMNIServers makes a backup first.");
    internal static ProvisionException NewerWorld() => new("This world was saved by a newer version of OMNIHost than this server has. Update the server in Settings (or update OMNIServers), then start it again. Nothing was changed.");
    internal static ProvisionException TooOld(string oldest) => new($"This world is from before Minecraft {oldest}, which is the oldest OMNIHost can take over. Open it once in Minecraft {oldest} or newer, then try again. Nothing was changed.");

    static readonly EnumerationOptions Deep = new() { RecurseSubdirectories = true, AttributesToSkip = FileAttributes.ReparsePoint, IgnoreInaccessible = true };

    // ---- which engine a world belongs to ------------------------------------------------

    /// <summary>A small file inside the world with the tag of the engine that runs it, so it travels with every backup and copy.</summary>
    public const string StampName = ".omnihost-engine";

    public static void Stamp(string world, string tag)
    {
        if (!Directory.Exists(world)) return;
        try { AppPaths.WriteAtomic(Path.Combine(world, StampName), tag); } catch { }
    }

    /// <summary>The tag of the engine whose own map format this world is in. Null: not in that format, or unknown to us.</summary>
    public static string? WriterTag(string world)
    {
        if (!HasEngineMapFiles(world)) return null;
        try { if (File.ReadAllText(Path.Combine(world, StampName)).Trim() is { Length: > 0 } tag) return tag; } catch { }
        return WorldVersion(world) is { } v ? PumpkinEngine.ReleaseForWorldVersion(v)?.Tag : null;
    }

    /// <summary>The engine to give a server folder that is being added.</summary>
    public static PumpkinEngine.Release EngineForFolder(string dir)
    {
        var world = Path.Combine(dir, PumpkinConfig.LevelName(dir));
        if (WriterTag(world) is { } tag && PumpkinEngine.ReleaseOf(tag) is { } r) return r;
        return WorldVersion(world) is { } v ? PumpkinEngine.Releases.FirstOrDefault(x => x.Opens(v)) ?? PumpkinEngine.Current : PumpkinEngine.Current;
    }

    // ---- before a start -------------------------------------------------------------------

    /// <summary>Throws when starting could harm the world. Returns lines for the console about anything it repaired.</summary>
    public static List<string> Check(string serverDir, string? engineTag, long? free = null)
    {
        var available = free ?? OmniHostTransfer.FreeBytes(serverDir);
        if (available < MinimumFreeBytes) throw DiskFull(available);
        var level = PumpkinConfig.LevelName(serverDir);
        OmniHostUpdate.Recover(serverDir, level);
        var world = Path.Combine(serverDir, level);
        var notes = new List<string>();
        if (RepairLevelFile(world) is { } n) notes.Add(n);
        if (engineTag is not null && PumpkinEngine.ReleaseOf(engineTag) is { } release)
        {
            var version = WorldVersion(world);
            if (HasEngineMapFiles(world))
            {
                // The engine only opens its own map format when this very release wrote it.
                var writer = WriterTag(world);
                if (version is null)
                    notes.Add("This world's main file is missing. The engine makes a new one, so the seed, time and game rules start over; what was built stays. A backup brings them back.");
                else if (writer is null) throw NewerWorld();
                else if (writer != release.Tag)
                {
                    int At(string tag) => Array.FindIndex(PumpkinEngine.Releases, x => x.Tag == tag);
                    if (At(writer) < 0 || At(writer) <= At(release.Tag)) throw NewerWorld();
                    throw NeedsUpdate(PumpkinEngine.MinecraftOf(writer), release.Minecraft);
                }
            }
            else if (version is { } v)   // the standard format: the engine converts it by itself
            {
                if (v > release.NewestWorldVersion) throw NewerWorld();
                if (v < release.OldestWorldVersion) throw TooOld(release.OldestWorld);
            }
        }
        notes.AddRange(KeepDamagedMapFiles(serverDir, world, available));
        return notes;
    }

    // ---- level.dat ------------------------------------------------------------------------

    /// <summary>The save version in a <c>level.dat</c>, null when the file is missing or damaged.</summary>
    public static int? LevelFileVersion(string levelFile)
    {
        byte[] nbt;
        try
        {
            using var f = File.OpenRead(levelFile);
            using var gz = new GZipStream(f, CompressionMode.Decompress);
            using var m = new MemoryStream();
            gz.CopyTo(m);
            nbt = m.ToArray();
        }
        catch { return null; }
        // An NBT int: type 3, the name's length, the name, then four bytes.
        ReadOnlySpan<byte> mark = [3, 0, 11, .. "DataVersion"u8];
        var at = nbt.AsSpan().IndexOf(mark);
        if (at < 0 || at + mark.Length + 4 > nbt.Length) return null;
        return System.Buffers.Binary.BinaryPrimitives.ReadInt32BigEndian(nbt.AsSpan(at + mark.Length, 4));
    }

    public static int? WorldVersion(string world) => LevelFileVersion(Path.Combine(world, "level.dat"));

    /// <summary>The engine keeps the save before last in <c>level.dat_old</c> but never reads it back. This does.</summary>
    public static string? RepairLevelFile(string world)
    {
        string main = Path.Combine(world, "level.dat"), spare = Path.Combine(world, "level.dat_old");
        var exists = File.Exists(main);
        if (!exists && !File.Exists(spare)) return null;   // no world yet
        if (LevelFileVersion(main) is not null) return null;
        if (LevelFileVersion(spare) is null) return exists ? throw WorldFileBroken() : null;
        if (exists) File.Move(main, Path.Combine(world, $"level.dat_damaged-{DateTimeOffset.UtcNow.ToUnixTimeSeconds()}"), overwrite: true);
        File.Copy(spare, main);
        return "This world's main file was damaged, so OMNIServers put its spare copy back. The damaged file was kept.";
    }

    // ---- map files (.pump) ----------------------------------------------------------------

    public static List<string> MapFiles(string world)
    {
        var dims = Path.Combine(world, "dimensions");
        return Directory.Exists(dims) ? Directory.EnumerateFiles(dims, "*.pump", Deep).ToList() : [];
    }

    public static bool HasEngineMapFiles(string world)
    {
        var dims = Path.Combine(world, "dimensions");
        return Directory.Exists(dims) && Directory.EnumerateFiles(dims, "*.pump", Deep).Any();
    }

    /// <summary>Reads a map file's table of contents (256 bytes, then 1024 pairs of place and length): false when it points past
    /// the end of the file or isn't one at all. An empty file, or one that was never finished, is fine.</summary>
    public static bool LooksWhole(string file)
    {
        const int headSize = 8448;
        var head = new byte[headSize];
        long size; int got;
        try
        {
            using var f = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            size = f.Length;
            if (size == 0) return true;
            got = f.ReadAtLeast(head, headSize, throwOnEndOfStream: false);
        }
        catch { return false; }
        if (head.AsSpan(0, got).IndexOfAnyExcept((byte)0) < 0) return size <= headSize;
        if (got != headSize || !head.AsSpan(0, 4).SequenceEqual("PUMP"u8)) return false;
        for (var i = 256; i < headSize; i += 8)
        {
            long place = System.Buffers.Binary.BinaryPrimitives.ReadUInt32BigEndian(head.AsSpan(i, 4)), length = System.Buffers.Binary.BinaryPrimitives.ReadUInt32BigEndian(head.AsSpan(i + 4, 4));
            if (place == 0 && length == 0) continue;
            if (place < 33 || place * 256 + length > size) return false;
        }
        return true;
    }

    /// <summary>The engine quietly makes new terrain where a map file is broken and saves it over the old one. Keep a copy first,
    /// so nothing is lost for good, and say so.</summary>
    public static List<string> KeepDamagedMapFiles(string serverDir, string world, long free)
    {
        var bad = MapFiles(world).Where(f => !LooksWhole(f)).ToList();
        if (bad.Count == 0) return [];
        var folder = Path.Combine(serverDir, DamagedDir, DateTimeOffset.UtcNow.ToUnixTimeSeconds().ToString());
        int kept = 0; var room = free - MinimumFreeBytes;
        foreach (var f in bad)
        {
            try
            {
                var size = new FileInfo(f).Length;
                if (size > room) continue;
                var dest = Path.Combine(folder, Path.GetRelativePath(serverDir, f));
                Directory.CreateDirectory(Path.GetDirectoryName(dest)!);
                File.Copy(f, dest);
                kept++; room -= size;
            }
            catch { }
        }
        var one = bad.Count == 1;
        return [$"{bad.Count} part{(one ? "" : "s")} of this world's map {(one ? "is" : "are")} damaged. The engine will make new land there. "
            + $"To get your buildings back, stop the server and restore a backup. {(kept == bad.Count ? "The damaged files were" : $"{kept} of the damaged files were")} kept in {DamagedDir}."];
    }

    // ---- after a save ---------------------------------------------------------------------

    /// <summary>Waits until no world file has changed for a moment: older engines say "saved" just before the last bytes are written.</summary>
    public static async Task WaitUntilQuietAsync(string world, TimeSpan? limit = null)
    {
        var end = DateTime.UtcNow + (limit ?? TimeSpan.FromSeconds(15));
        var last = Fingerprint(world);
        while (DateTime.UtcNow < end)
        {
            await Task.Delay(700);
            var now = Fingerprint(world);
            if (now.SetEquals(last)) return;
            last = now;
        }
    }

    /// <summary>Every file of the world with its size and time: two equal ones mean nothing was written in between.</summary>
    public static HashSet<(string, long, DateTime)> Fingerprint(string world)
    {
        var marks = new HashSet<(string, long, DateTime)>();
        try { foreach (var f in new DirectoryInfo(world).EnumerateFiles("*", Deep)) marks.Add((f.FullName, f.Length, f.LastWriteTimeUtc)); } catch { }
        return marks;
    }

    /// <summary>Did the last run end by itself with everything saved? Read from the end of the engine's own log.</summary>
    public static bool EndedCleanly(string serverDir)
    {
        try
        {
            using var f = new FileStream(Path.Combine(serverDir, "logs", "latest.log"), FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            f.Seek(Math.Max(0, f.Length - 2048), SeekOrigin.Begin);
            using var r = new StreamReader(f, Encoding.UTF8);
            return r.ReadToEnd().Contains("The server has stopped");
        }
        catch { return false; }
    }
}

/// <summary>
/// Moves a world to a newer engine, which is one way: a checked backup first, then the old engine turns a COPY into the
/// standard Minecraft format, and only a finished copy takes the world's place. The new engine reads that format on its next start.
/// </summary>
public static class OmniHostUpdate
{
    public const string Staging = ".omnihost-update";
    public const string AsidePrefix = ".omnihost-before-";

    /// <summary>The release a server should move to: when its engine is older, or when its world still is (after an old backup was
    /// restored, say). Null when both are current, or it runs its own program.</summary>
    public static PumpkinEngine.Release? Available(string serverDir, string launchTarget)
    {
        if (OmniHostAdapter.EngineTag(launchTarget, serverDir) is not { } tag || PumpkinEngine.ReleaseOf(tag) is null) return null;
        if (tag != PumpkinEngine.PinnedTag) return PumpkinEngine.Current;
        var writer = OmniHostGuard.WriterTag(Path.Combine(serverDir, PumpkinConfig.LevelName(serverDir)));
        return writer is null || writer == tag || PumpkinEngine.ReleaseOf(writer) is null ? null : PumpkinEngine.Current;
    }

    /// <summary>A power cut between the two renames below leaves the world under its waiting name: put it back.</summary>
    public static void Recover(string serverDir, string level)
    {
        string world = Path.Combine(serverDir, level), old = Path.Combine(serverDir, AsidePrefix + level);
        if (!Directory.Exists(old) || Directory.Exists(world)) return;
        try { Directory.Move(old, world); }
        catch (Exception e) { throw new ProvisionException($"An update of this world was interrupted, and its folder couldn't be put back: {e.Message} Rename {AsidePrefix + level} to {level}, then try again.", e); }
    }

    /// <summary>Returns the new engine's program. The caller stores it only after this returns.</summary>
    public static async Task<string> RunAsync(string serverDir, string launchTarget, string? engines = null, IProgress<string>? progress = null)
    {
        if (OmniHostAdapter.EngineTag(launchTarget, serverDir) is null) throw new ProvisionException("This server uses its own engine program, so OMNIServers can't update it.");
        var level = PumpkinConfig.LevelName(serverDir);
        Recover(serverDir, level);
        var world = Path.Combine(serverDir, level);
        // Before anything else: with only the spare main file left, the world would look like it isn't there.
        OmniHostGuard.RepairLevelFile(world);
        var steps = progress is null ? null : new Relay(progress);

        // The world decides which old engine is needed, not the server: a restored backup can be older.
        string? old = null;
        if (OmniHostGuard.HasEngineMapFiles(world))
        {
            if (OmniHostGuard.WriterTag(world) is not { } tag || PumpkinEngine.ReleaseOf(tag) is null) throw OmniHostGuard.NewerWorld();
            if (tag != PumpkinEngine.PinnedTag) old = await PumpkinEngine.EnsureInstalledAsync(steps, tag: tag, root: engines);
        }
        else if (OmniHostGuard.WorldVersion(world) is { } v && v < PumpkinEngine.Current.OldestWorldVersion) throw OmniHostGuard.TooOld(PumpkinEngine.Current.OldestWorld);
        var made = await PumpkinEngine.EnsureInstalledAsync(steps, root: engines);
        await Task.Run(() => Convert(serverDir, level, old, progress));
        return made;
    }

    sealed class Relay(IProgress<string> to) : IProgress<ProvisionProgress> { public void Report(ProvisionProgress p) => to.Report(p.Message); }

    static void Convert(string serverDir, string level, string? engine, IProgress<string>? progress)
    {
        var world = Path.Combine(serverDir, level);
        if (!Directory.Exists(world)) return;   // never started: nothing to move

        long need = OmniHostTransfer.SizeOf(world) * 3 + OmniHostGuard.MinimumFreeBytes, free = OmniHostTransfer.FreeBytes(serverDir);
        if (free < need) throw new ProvisionException($"Updating needs about {OmniHostTransfer.Format(need)} free for a backup and a copy of the world, and {OmniHostTransfer.Format(free)} is free. Nothing was changed.");

        progress?.Report("Backing up first…");
        var b = BackupManager.BackupNow(serverDir, "before the OMNIHost update", "pre-update");
        if (!BackupManager.VerifyAndRecord(serverDir, b.Id)) throw new ProvisionException("The safety backup didn't pass its check, so OMNIServers stopped before touching the world.");
        if (engine is null) return;   // in the standard format already, or on the new engine

        progress?.Report("Updating a copy of the world…");
        var stage = Path.Combine(serverDir, Staging);
        if (Directory.Exists(stage)) Directory.Delete(stage, true);
        Directory.CreateDirectory(stage);
        try
        {
            File.Copy(Path.Combine(serverDir, PumpkinConfig.FileName), Path.Combine(stage, PumpkinConfig.FileName));
            var copy = Path.Combine(stage, level);
            CopyAll(world, copy);
            File.Delete(Path.Combine(copy, OmniHostGuard.StampName));
            var before = OmniHostGuard.MapFiles(world).Count;
            var r = Proc.Run(engine, ["--convert-world", "anvil"], stage, TimeSpan.FromHours(6));
            var left = OmniHostGuard.MapFiles(copy).Count;
            if (r is not { Success: true } || left != 0 || OmniHostGuard.WorldVersion(copy) is null)
            {
                var why = r is null ? "the engine didn't start" : OmniHostLog.FirstError(r.StdOut + "\n" + r.StdErr) ?? $"{before - left} of {before} map files were converted";
                throw new ProvisionException($"The world couldn't be updated ({why}). Your world was not changed, and the backup was kept.");
            }

            progress?.Report("Putting the updated world in place…");
            var aside = Path.Combine(serverDir, AsidePrefix + level);
            if (Directory.Exists(aside)) Directory.Delete(aside, true);   // the world is in place and backed up
            try { Directory.Move(world, aside); }
            catch (Exception e) { throw new ProvisionException($"The world's folder is in use by another program, so nothing was changed: {e.Message}", e); }
            try { Directory.Move(copy, world); }
            catch (Exception e)
            {
                Recover(serverDir, level);
                throw new ProvisionException($"The updated world couldn't be put in place, so the old one was put back: {e.Message}", e);
            }
            try { Directory.Delete(aside, true); } catch { }   // the checked backup has it
        }
        finally { try { Directory.Delete(stage, true); } catch { } }
    }

    static void CopyAll(string from, string to)
    {
        Directory.CreateDirectory(to);
        foreach (var f in Directory.EnumerateFiles(from)) File.Copy(f, Path.Combine(to, Path.GetFileName(f)));
        foreach (var d in Directory.EnumerateDirectories(from)) CopyAll(d, Path.Combine(to, Path.GetFileName(d)));
    }
}
