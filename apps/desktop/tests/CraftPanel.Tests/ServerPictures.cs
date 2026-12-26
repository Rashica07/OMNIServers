using System.Linq;
using Avalonia;
using Avalonia.VisualTree;
using Avalonia.Headless.XUnit;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core.Adapters;
using CraftPanel.Core;
using CraftPanel.Core.Runtime;
using Xunit;

namespace CraftPanel.Tests;

/// <summary>Pictures of a server's page in every state, at the same sizes and under the same names as
/// <c>ZZServerPictures</c> of the Mac app draws them. Nothing is started: the states are made up.</summary>
public class ServerPictures
{
    static readonly string[] Lines =
    [
        "[12:00:01] [Server thread/INFO]: Starting minecraft server version 1.21.1", "[12:00:05] [Server thread/INFO]: Done (3.2s)! For help, type \"help\"",
        "[12:00:09] [Server thread/INFO]: Steve joined the game", "[12:00:11] [Server thread/INFO]: Alex joined the game",
        "[12:00:15] [Server thread/INFO]: <Steve> hello there, this is a longer message to see how it wraps in the box",
        "[12:00:20] [Server thread/WARN]: Can't keep up! Is the server overloaded?", "[12:00:21] [Server thread/ERROR]: Couldn't save the chunk",
    ];

    static void Shoot(string name, string theme, double w, double h, ServerStatus status, ServerSection section = ServerSection.Console, bool log = false)
    {
        using var _ = Shot.Seed();
        var main = new MainViewModel();
        var server = main.Servers[1];
        var rt = server.Runtime;
        if (log) { Directory.CreateDirectory(Path.Combine(server.Record.Path, "logs")); File.WriteAllText(Path.Combine(server.Record.Path, "logs", "latest.log"), string.Join("\n", Lines) + "\n"); }
        if (status != ServerStatus.Stopped) { foreach (var l in Lines) rt.Push(LogStream.Stdout, l); rt.Push(LogStream.System, "> say hi"); }
        rt.ForceStateForTest(status, startedAt: status == ServerStatus.Stopped ? null : DateTime.Now.AddMinutes(-72));
        AppServices.Metrics.Inject(server.Id, Enumerable.Range(0, 40).Select(i => new MetricSample(DateTime.UtcNow.AddSeconds(-3 * (40 - i)), 1800 + i * 9, 8 + 6 * Math.Sin(i / 4.0))));
        main.Open(server.Id, section);
        var page = (ServerDetailViewModel)main.Content!;
        if (log) ((ConsoleViewModel)page.Section!).LogMode = true;
        var window = Shot.Host(new ServerDetailView { DataContext = page }, w, h, theme);
        window.Show(); Shot.Settle(500);
        Shot.Save(window, name); window.Close();
        rt.ForceStateForTest(ServerStatus.Stopped);
    }

    /// <summary>Every other page still opens and fits beside the new list of pages (their own look is phase 6).</summary>
    [AvaloniaFact]
    public void EveryPageFitsInTheFrame()
    {
        foreach (var section in Enum.GetValues<ServerSection>().Where(s => s != ServerSection.Console && s.AppliesTo(ServerType.Paper)))
            Shoot($"fit-{section}", "dark", 620, 560, ServerStatus.Stopped, section);
    }

    [AvaloniaTheory]
    [InlineData("dark")] [InlineData("light")]
    public void Pictures(string theme)
    {
        foreach (var (name, status) in new[] { ("stopped", ServerStatus.Stopped), ("running", ServerStatus.Running), ("starting", ServerStatus.Starting), ("stopping", ServerStatus.Stopping), ("crashed", ServerStatus.Crashed) })
            Shoot($"server-{name}-{theme}", theme, 920, 740, status);
        Shoot($"server-running-small-{theme}", theme, 620, 560, ServerStatus.Running);
        Shoot($"server-stopped-small-{theme}", theme, 620, 560, ServerStatus.Stopped);
        Shoot($"server-chat-{theme}", theme, 920, 740, ServerStatus.Running, ServerSection.Chat);
        Shoot($"server-log-{theme}", theme, 920, 740, ServerStatus.Running, log: true);
    }
}

/// <summary>The states a picture of a running or stopped server doesn't show, as <c>testRenderServerPageNotices</c> of the Mac app.</summary>
public class ServerNoticePictures
{
    static void Shoot(string name, string theme, ServerStatus status, bool eula = false, bool reattached = false)
    {
        using var _ = Shot.Seed();
        var main = new MainViewModel();
        var server = main.Servers[1];
        server.Runtime.Push(LogStream.Stdout, "[12:00:01] [Server thread/INFO]: Starting minecraft server version 1.21.1");
        server.Runtime.Push(LogStream.Stdout, "[12:00:20] [Server thread/WARN]: Can't keep up! Is the server overloaded?");
        server.Runtime.ForceStateForTest(status, reattached, needsEula: eula, startedAt: DateTime.Now);
        main.Open(server.Id);
        var window = Shot.Host(new ServerDetailView { DataContext = (ServerDetailViewModel)main.Content! }, 620, 560, theme);
        window.Show(); Shot.Settle(500);
        var send = window.GetVisualDescendants().OfType<Avalonia.Controls.Button>().First(b => b.Name == "SendButton");
        var bottom = send.TranslatePoint(new Avalonia.Point(0, send.Bounds.Height), window)!.Value.Y;
        Assert.True(bottom <= 560, $"{name}: the command line ends at {bottom}");
        Shot.Save(window, name); window.Close();
        server.Runtime.ForceStateForTest(ServerStatus.Stopped);
    }

    [AvaloniaTheory]
    [InlineData("dark")] [InlineData("light")]
    public void Pictures(string theme)
    {
        Shoot($"notice-eula-{theme}", theme, ServerStatus.Crashed, eula: true);
        Shoot($"notice-reattached-{theme}", theme, ServerStatus.Running, reattached: true);
        Shoot($"notice-many-{theme}", theme, ServerStatus.Running, reattached: true);
    }
}
