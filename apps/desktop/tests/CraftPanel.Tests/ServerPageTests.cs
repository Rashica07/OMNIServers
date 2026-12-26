using System.Linq;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.Input;
using Avalonia.Headless;
using Xunit;
using Avalonia;
using Avalonia.VisualTree;
using CraftPanel.App.Controls;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.Core;
using CraftPanel.Core.Adapters;
using CraftPanel.Core.Runtime;

namespace CraftPanel.Tests;

/// <summary>The server page: what fits, what the big button says, how lines are coloured. The first three tables are the
/// same as <c>ServerPageTests.swift</c> in the Mac app.</summary>
public class ServerPageTests
{
    [Theory]
    [InlineData(900, true, true, true)] [InlineData(896, true, true, true)] [InlineData(895, true, true, false)] [InlineData(696, true, true, false)]
    [InlineData(695, true, false, false)] [InlineData(623, true, false, false)] [InlineData(623, false, false, false)] [InlineData(696, false, true, false)] [InlineData(1200, false, true, false)]
    public void Layout(double width, bool running, bool names, bool players) => Assert.Equal(new ServerPage.Layout(names, players), ServerPage.LayoutFor(width, running));

    [Theory]
    [InlineData(ServerStatus.Stopped, "Start", "play", true, false)] [InlineData(ServerStatus.Crashed, "Start", "play", true, false)] [InlineData(ServerStatus.Unknown, "Start", "play", true, false)]
    [InlineData(ServerStatus.Starting, "Stop", "stop", false, false)] [InlineData(ServerStatus.Running, "Stop", "stop", false, false)] [InlineData(ServerStatus.Stopping, "Stopping…", null, false, true)]
    public void PowerButton(ServerStatus status, string word, string? icon, bool primary, bool busy) =>
        Assert.Equal(new ServerPage.Power(word, icon, primary, busy), ServerPage.PowerFor(status));

    [Theory]
    [InlineData("[1] [Server thread/INFO]: a", LogStream.Stdout, ConsoleSeverity.Info)] [InlineData("[1] [Server thread/WARN]: a", LogStream.Stdout, ConsoleSeverity.Warn)]
    [InlineData("[x WARN] a", LogStream.Stdout, ConsoleSeverity.Warn)] [InlineData("[1] [Server thread/ERROR]: a", LogStream.Stdout, ConsoleSeverity.Error)]
    [InlineData("[1] [main/FATAL]: a", LogStream.Stdout, ConsoleSeverity.Error)] [InlineData("SEVERE: a", LogStream.Stdout, ConsoleSeverity.Error)]
    [InlineData("at java.base/x", LogStream.Stderr, ConsoleSeverity.Error)] [InlineData("> say hi", LogStream.System, ConsoleSeverity.System)]
    public void Severity(string text, LogStream stream, ConsoleSeverity want) => Assert.Equal(want, ConsoleLines.Severity(text, stream));

    [Fact]
    public void Prefix()
    {
        Assert.Equal(("[12:00:00] [Server thread/INFO]: ", "Done"), ConsoleLines.Split("[12:00:00] [Server thread/INFO]: Done"));
        Assert.Equal(("", "plain [1]"), ConsoleLines.Split("plain [1]"));
        Assert.Equal(("", "[never closed"), ConsoleLines.Split("[never closed"));
    }

    // ---- the page itself, on made-up servers: nothing is ever started ------------------------------

    static (Window W, MainViewModel Main, ServerDetailViewModel Page) Open(double w = 900, double h = 600)
    {
        var main = new MainViewModel();
        var server = main.Servers.First();
        main.Open(server.Id);
        var page = (ServerDetailViewModel)main.Content!;
        var view = new CraftPanel.App.Views.ServerDetailView { DataContext = page };
        var window = Shot.Host(view, w, h);
        window.Show(); Shot.Settle(200);
        return (window, main, page);
    }

    static T Find<T>(Window w, string name) where T : Control => w.GetVisualDescendants().OfType<T>().First(c => c.Name == name);

    [AvaloniaFact]
    public void TheBigButtonFollowsTheServer()
    {
        using var _ = Shot.Seed();
        var (w, _, page) = Open();
        var button = Find<Button>(w, "PowerButton");
        Assert.Equal((true, "Start", true), (button.Classes.Contains("primary"), page.PowerWord, button.IsEffectivelyEnabled));
        Assert.Equal(44, button.Bounds.Height);

        page.Server.Runtime.ForceStateForTest(ServerStatus.Running); Shot.Settle(200);
        Assert.Equal((false, "Stop", true), (button.Classes.Contains("primary"), page.PowerWord, button.IsEffectivelyEnabled));

        page.Server.Runtime.ForceStateForTest(ServerStatus.Stopping); Shot.Settle(200);
        Assert.Equal((true, "Stopping…", false), (button.Classes.Contains("busy"), page.PowerWord, button.IsEffectivelyEnabled));
        page.Server.Runtime.ForceStateForTest(ServerStatus.Stopped); Shot.Settle(100);
        w.Close();
    }

    [AvaloniaFact]
    public void ANarrowPageShowsIconsAndNoPlayers()
    {
        using var _ = Shot.Seed();
        var (w, _, page) = Open(623, 540);
        page.Server.Runtime.ForceStateForTest(ServerStatus.Running); Shot.Settle(250);
        var rows = Find<SideList>(w, "Pages").Children.OfType<SideRow>().ToList();
        Assert.All(rows, r => Assert.Contains("rail", r.Classes));
        Assert.All(rows, r => Assert.Equal(40, r.Bounds.Height));
        Assert.False(Find<Grid>(w, "Players").IsVisible);

        page.Width = 940; Shot.Settle(250);
        Assert.All(rows, r => Assert.DoesNotContain("rail", r.Classes));
        Assert.True(Find<Grid>(w, "Players").IsVisible);
        page.Server.Runtime.ForceStateForTest(ServerStatus.Stopped); Shot.Settle(100);
        w.Close();
    }

    [AvaloniaFact]
    public void ClickingTheBigButtonStartsOrStops()
    {
        using var _ = Shot.Seed();
        var (w, _, page) = Open();
        var did = new List<string>();
        page.Starter = s => { did.Add("start " + s.Name); return Task.CompletedTask; };
        page.Stopper = s => did.Add("stop " + s.Name);
        var button = Find<Button>(w, "PowerButton");
        void Click()
        {
            var at = button.TranslatePoint(new Point(button.Bounds.Width / 2, button.Bounds.Height / 2), w)!.Value;
            w.MouseDown(at, MouseButton.Left); w.MouseUp(at, MouseButton.Left); Shot.Settle(150);
        }
        Click();
        page.Server.Runtime.ForceStateForTest(ServerStatus.Running); Shot.Settle(200); Click();
        page.Server.Runtime.ForceStateForTest(ServerStatus.Stopping); Shot.Settle(200); Click();       // switched off: nothing happens
        Assert.Equal(["start " + page.Server.Name, "stop " + page.Server.Name], did);
        page.Server.Runtime.ForceStateForTest(ServerStatus.Stopped); Shot.Settle(100);
        w.Close();
    }

    /// <summary>Resizing must not rebuild the page on screen: what was typed would be lost.</summary>
    [AvaloniaFact]
    public void ResizingKeepsThePageAndWhatWasTyped()
    {
        using var _ = Shot.Seed();
        var (w, _, page) = Open(1000, 700);
        var console = (ConsoleViewModel)page.Section!;
        console.Command = "say hi"; console.Filter = "Done";
        w.Width = 640; Shot.Settle(250);
        Assert.Same(console, page.Section);
        Assert.Equal(("say hi", "Done"), (console.Command, console.Filter));
        w.Close();
    }

    [AvaloniaFact]
    public void AToastNeverLiesOverTheLineYouTypeIn()
    {
        using var _ = Shot.Seed();
        var main = new MainViewModel();
        main.Open(main.Servers.First().Id);
        var window = new CraftPanel.App.Views.MainWindow { DataContext = main, Width = 900, Height = 600 };
        window.Show(); Shot.Settle(300);
        var page = (ServerDetailViewModel)main.Content!;
        foreach (var section in new[] { ServerSection.Console, ServerSection.Chat })
        {
            page.Select(section); Shot.Settle(250);
            ToastService.Shared.Clear();
            ToastService.Shared.Show("Console copied", "Paste it where you need help.", "copy", "ok"); Shot.Settle(700);
            var send = Find<Button>(window, "SendButton");
            var toast = window.GetVisualDescendants().OfType<CraftPanel.App.Views.ToastView>().First();
            double Top(Control c) => c.TranslatePoint(default, window)!.Value.Y;
            Assert.True(Top(toast) + toast.Bounds.Height <= Top(send), $"{section}: toast ends at {Top(toast) + toast.Bounds.Height}, Send starts at {Top(send)}");
        }
        ToastService.Shared.Clear();
        window.Close();
    }
}
