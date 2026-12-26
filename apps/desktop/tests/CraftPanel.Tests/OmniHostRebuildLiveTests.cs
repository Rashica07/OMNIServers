using System.Diagnostics;
using CraftPanel.Core;
using CraftPanel.Core.Adapters;
using CraftPanel.Core.Backups;
using CraftPanel.Core.Runtime;
using Xunit;

namespace CraftPanel.Tests;

/// <summary>Runs the real engines, so it only runs when asked: <c>OMNI_ENGINES</c> is a folder with <c>&lt;tag&gt;/pumpkin</c>, <c>OMNI_WORLD</c> a stopped
/// server folder made by 0.2.2 with stone at 0 150 0. Works on copies; nothing here touches a real server.</summary>
public class OmniHostRebuildLiveTests(ITestOutputHelper output)
{
    static readonly string? Engines = Environment.GetEnvironmentVariable("OMNI_ENGINES"), World = Environment.GetEnvironmentVariable("OMNI_WORLD");

    static void Copy(string from, string to)
    {
        Directory.CreateDirectory(to);
        foreach (var f in Directory.EnumerateFiles(from)) File.Copy(f, Path.Combine(to, Path.GetFileName(f)));
        foreach (var d in Directory.EnumerateDirectories(from)) Copy(d, Path.Combine(to, Path.GetFileName(d)));
    }

    static ServerRecord Server(TempDir t, PumpkinEngine.Release r)
    {
        var dir = Path.Combine(t.Path, "s");
        if (!Directory.Exists(dir))
        {
            Copy(World!, dir);
            File.WriteAllText(Path.Combine(dir, "pumpkin.toml"), PumpkinConfig.Setting(PumpkinConfig.Text(dir), "networking.java", "address", $"\"127.0.0.1:{OmniHostControl.FreePort()}\""));
        }
        return new ServerRecord { Name = "live", Path = dir, ServerType = ServerType.OmniHost, LaunchTarget = PumpkinEngine.BinaryPath(r.Tag, Engines), McVersion = r.Minecraft, JavaPath = "", RamMB = 1024, Schedule = ScheduleConfig.For(ServerType.OmniHost) };
    }

    static async Task Wait(ServerRuntime rt, ServerStatus s, int seconds = 60)
    {
        for (var i = 0; i < seconds * 10 && rt.Status != s; i++) await Task.Delay(100);
        Assert.True(rt.Status == s, $"{rt.Status}, not {s}\n" + string.Join("\n", rt.Lines().TakeLast(12).Select(l => l.Text)));
    }

    static async Task<bool> BackUp(ServerRuntime rt, string dir)
    {
        Assert.True(await rt.PauseSavesAsync());
        try { return BackupManager.VerifyAndRecord(dir, BackupManager.BackupNow(dir, null, "manual").Id); } finally { rt.ResumeSaves(); }
    }

    static void Signal(int pid, string name) => Process.Start("kill", ["-" + name, pid.ToString()]).WaitForExit();

    [Fact]
    public async Task OldEngineThenUpdateThenCrashThenReattach()
    {
        if (Engines is null || World is null) return;
        using var t = new TempDir();
        PumpkinEngine.Release old = PumpkinEngine.Releases[^1], now = PumpkinEngine.Current;
        var rec = Server(t, old); var dir = rec.Path;
        var rt = new ServerRuntime(rec.Id);
        try
        {
            rt.Start(rec); await Wait(rt, ServerStatus.Running);
            Assert.True(await OmniHostControl.IsAliveAsync(PumpkinConfig.Control(dir)!));
            Assert.True(await OmniHostControl.AnswersPingAsync(PumpkinConfig.JavaPortOf(dir)!.Value));
            Assert.True(await BackUp(rt, dir));
            rt.Stop(); await Wait(rt, ServerStatus.Stopped);
            Assert.True(OmniHostGuard.EndedCleanly(dir));

            rec = Server(t, now); rt = new ServerRuntime(rec.Id);
            Assert.Contains("choose Update world", Assert.Throws<ProvisionException>(() => rt.Start(rec)).Message);
            Assert.Equal(now, OmniHostUpdate.Available(dir, rec.LaunchTarget));
            rec.LaunchTarget = await OmniHostUpdate.RunAsync(dir, rec.LaunchTarget, Engines);
            rt.Start(rec); await Wait(rt, ServerStatus.Running);
            rt.SendCommand("forceload add 0 0"); await Task.Delay(3000);
            rt.SendCommand("execute if block 0 150 0 minecraft:stone"); await Task.Delay(1000);
            Assert.Contains(rt.Lines(), l => l.Text.Contains("Test passed"));
            Assert.True(await BackUp(rt, dir));
            Assert.Null(OmniHostUpdate.Available(dir, rec.LaunchTarget));

            Signal(rt.Pid!.Value, "KILL"); await Wait(rt, ServerStatus.Crashed);
            rt.Start(rec); await Wait(rt, ServerStatus.Running);

            // A second runtime stands in for OMNIServers after a restart.
            var again = new ServerRuntime(rec.Id);
            Assert.True(again.Adopt(rec));
            Assert.True(await again.PauseSavesAsync()); again.ResumeSaves();
            again.Stop(); await Wait(again, ServerStatus.Stopped);
            output.WriteLine(string.Join("\n", rt.Lines().Concat(again.Lines()).Select(l => l.Text).Where(l => !l.Contains('█'))));
        }
        finally { rt.Kill(); }
    }

    [Fact]
    public async Task AFrozenServerIsNoticedEndedAndBroughtBack()
    {
        if (Engines is null || World is null) return;
        using var t = new TempDir();
        var rec = Server(t, PumpkinEngine.Releases[^1]);
        var store = new ServerStore(Path.Combine(t.Path, "servers.json")); store.Add(rec);
        var pm = new ProcessManager(); var rt = pm.Runtime(rec.Id);
        using var sched = new Scheduler(store, pm, new AppSettings());
        try
        {
            // Started outside and then adopted: on a Mac, .NET itself gets stuck when one of its own children is suspended.
            OmniHostAdapter.PrepareFolder(rec.Path, PumpkinEngine.Releases[^1].Tag);
            var sh = Process.Start(new ProcessStartInfo("sh", ["-c", "\"$0\" </dev/null >/dev/null 2>&1 & echo $!", rec.LaunchTarget]) { WorkingDirectory = rec.Path, RedirectStandardOutput = true, UseShellExecute = false })!;
            var pid = int.Parse(sh.StandardOutput.ReadLine()!);
            ServerSession.Write(rec.Path, new(pid, DateTimeOffset.UtcNow.ToUnixTimeSeconds(), null, null));
            await Task.Delay(3000);
            Assert.True(rt.Adopt(rec));
            await Task.Delay(35_000);   // the first answer arms it
            Signal(pid, "STOP");
            for (var i = 0; i < 330 && rt.Status != ServerStatus.Starting && (rt.Pid is null || rt.Pid == pid); i++) await Task.Delay(1000);
            await Wait(rt, ServerStatus.Running);
            Assert.NotEqual(pid, rt.Pid);
            output.WriteLine(string.Join("\n", rt.Lines().Select(l => l.Text).Where(l => !l.Contains('█'))));
            pm.StopAll(); await Wait(rt, ServerStatus.Stopped);
        }
        finally { pm.ForceKillAll(); }
    }
}
