using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Threading;
using CraftPanel.App.Services;
using CraftPanel.Core;
using CraftPanel.Core.Runtime;

namespace CraftPanel.Tests;

/// <summary>Renders a control/window to PNG (headless Skia) so screens can be reviewed without a display.</summary>
public static class Shot
{
    public static string Dir => Environment.GetEnvironmentVariable("CP_SHOTS") ?? Path.Combine(Path.GetTempPath(), "cp-shots");

    public static string Save(Window window, string name)
    {
        window.Show();
        Settle(250);        // colours fade when something is chosen; a picture halfway shows a look nobody sees
        var frame = window.CaptureRenderedFrame() ?? throw new InvalidOperationException("no frame");
        Directory.CreateDirectory(Dir);
        var path = Path.Combine(Dir, name + ".png");
        frame.Save(path);
        return path;
    }

    /// <summary>
    /// Lets fades and slides move for a while. It hands the thread to Avalonia's own loop between the frames: with only
    /// RunJobs and a sleep, every animation takes one step and then stands still.
    /// </summary>
    public static void Settle(int ms = 600)
    {
        for (var end = Environment.TickCount64 + ms; Environment.TickCount64 < end;)
        {
            var frame = new DispatcherFrame();
            DispatcherTimer.RunOnce(() => frame.Continue = false, TimeSpan.FromMilliseconds(15));
            Dispatcher.UIThread.PushFrame(frame);
            AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        }
        Dispatcher.UIThread.RunJobs();
    }

    /// <summary>Lets things move until something is true. False when it never becomes true.</summary>
    public static bool Until(Func<bool> done, int ms = 5000)
    {
        for (var end = Environment.TickCount64 + ms; Environment.TickCount64 < end;) { if (done()) return true; Settle(30); }
        return done();
    }

    /// <summary>The largest difference in any colour channel of any pixel, 0 to 255.</summary>
    public static int BiggestDifference(string fileA, string fileB)
    {
        using var a = SkiaSharp.SKBitmap.Decode(fileA); using var b = SkiaSharp.SKBitmap.Decode(fileB);
        if (a.Width != b.Width || a.Height != b.Height) return 255;
        var most = 0;
        for (var y = 0; y < a.Height; y++)
            for (var x = 0; x < a.Width; x++)
            {
                SkiaSharp.SKColor p = a.GetPixel(x, y), q = b.GetPixel(x, y);
                most = Math.Max(most, Math.Max(Math.Abs(p.Red - q.Red), Math.Max(Math.Abs(p.Green - q.Green), Math.Abs(p.Blue - q.Blue))));
            }
        return most;
    }

    public static Window Host(Control content, double w, double h, string? theme = null)
    {
        if (theme is not null) CraftPanel.App.Services.Palette.Make(theme).Apply(Application.Current!);
        return new Window { Width = w, Height = h, Content = content, Background = null };
    }

    /// <summary>Fresh, isolated services with a few seeded servers.</summary>
    public static TempDir Seed(bool withServers = true, int count = 3)
    {
        var t = new TempDir();
        AppPaths.DataOverride = t.Path;
        var settings = AppSettings.Load(Path.Combine(t.Path, "settings.json"));
        var store = new ServerStore(Path.Combine(t.Path, "servers.json"));
        var pm = new ProcessManager();
        AppServices.InitForTests(store, settings, pm);
        if (withServers)
        {
            foreach (var (name, type, ver, ram) in new[] { ("MCServ", ServerType.Fabric, "26.2", 4096u), ("Survival SMP", ServerType.Paper, "1.21.1", 6144u), ("Modded", ServerType.NeoForge, "1.21.1", 8192u),
                                                           ("The very long name of a server that nobody shortened", ServerType.Paper, "1.20.4", 2048u), ("Creative", ServerType.Vanilla, "26.2", 4608u) }.Take(count))
            {
                var dir = Path.Combine(t.Path, "servers", name); Directory.CreateDirectory(dir);
                File.WriteAllText(Path.Combine(dir, "server.properties"), "server-port=25565\nmotd=Hello\nmax-players=20\ndifficulty=normal\ngamemode=survival\nonline-mode=true\n");
                store.Add(new ServerRecord { Name = name, Path = dir, ServerType = type, McVersion = ver, LaunchTarget = "server.jar", RamMB = ram });
            }
        }
        return t;
    }
}
