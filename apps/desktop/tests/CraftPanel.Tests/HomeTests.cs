using System.Text.RegularExpressions;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Automation.Peers;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Input;
using Avalonia.Threading;
using Avalonia.VisualTree;
using CraftPanel.App.Controls;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core;
using CraftPanel.Core.Adapters;
using CraftPanel.Core.Runtime;
using Xunit;

namespace CraftPanel.Tests;

/// <summary>The rules behind the sidebar and the Overview. The Mac app has the same table (<c>HomeRulesTests.swift</c>).</summary>
public class HomeRulesTests
{
    [Theory]
    [InlineData(1, 830, "1")] [InlineData(2, 830, "2")] [InlineData(3, 830, "3")] [InlineData(4, 830, "2,2")] [InlineData(5, 830, "3,2")] [InlineData(7, 830, "3,2,2")]
    [InlineData(3, 787, "2,1")] [InlineData(3, 788, "3")] [InlineData(3, 200, "1,1,1")] [InlineData(0, 830, "")] [InlineData(3, 5000, "3")]
    public void CardsShareTheRowsOut(int count, double width, string rows) => Assert.Equal(rows, string.Join(",", Block.Rows(count, width, 260, 3)));

    /// <summary>The Performance page's three tiles. 514 is the page in the smallest window (900 wide).</summary>
    [Theory]
    [InlineData(514, "2,1")] [InlineData(607, "2,1")] [InlineData(608, "3")]
    public void PerformanceTilesStandTwoAndOneWhenNarrow(double width, string rows) => Assert.Equal(rows, string.Join(",", Block.Rows(3, width, 200, 3)));

    [Theory]
    [InlineData(692, "4")] [InlineData(691, "2,2")] [InlineData(564, "2,2")]
    public void FourTilesBecomeTwoAndTwo(double width, string rows)
    {
        // room for three would be 3 and 1 lying about: rows are shared out evenly, so it is 2 and 2
        Assert.Equal(rows, string.Join(",", Block.Rows(4, width, 170, 4)));
    }

    [Fact]
    public void OnlyTheBlocksOwnCornersAreLarge()
    {
        Assert.Equal([new CornerRadius(24)], Block.Corners([1]));
        Assert.Equal([new(24, 6, 6, 24), new(6, 6, 6, 6), new(6, 24, 24, 6)], Block.Corners([3]));
        Assert.Equal([new(24, 6, 6, 6), new(6, 6, 6, 6), new(6, 24, 6, 6), new(6, 6, 6, 24), new(6, 6, 24, 6)], Block.Corners([3, 2]));
        Assert.Equal([new(24, 24, 6, 6), new(6, 6, 24, 24)], Block.Corners([1, 1]));
    }

    [Fact]
    public void TheChosenRowIsAPill()
    {
        Assert.Equal([(20, 14), (23, 23), (14, 6), (6, 20)], Enumerable.Range(0, 4).Select(i => SideList.Corners(i, 4, 1)));
        Assert.Equal([(20, 6), (6, 20)], Enumerable.Range(0, 2).Select(i => SideList.Corners(i, 2, -1)));
    }

    [Fact]
    public void AJobOnlyFitsServersInTheRightState()
    {
        foreach (var s in Enum.GetValues<ServerStatus>())
        {
            Assert.Equal(s is ServerStatus.Stopped or ServerStatus.Crashed or ServerStatus.Unknown, ServerJob.Start.Fits(s));
            Assert.Equal(s is ServerStatus.Starting or ServerStatus.Running, ServerJob.Stop.Fits(s));
            Assert.True(ServerJob.BackUp.Fits(s));
        }
    }

    [Fact]
    public void OneNoticeSaysHowAJobWent()
    {
        Assert.Equal(("Starting 2 servers", ""), ServerActions.Summary(ServerJob.Start, 2, []));
        Assert.Equal(("Stopping 1 server", ""), ServerActions.Summary(ServerJob.Stop, 1, []));
        Assert.Equal(("3 servers backed up", ""), ServerActions.Summary(ServerJob.BackUp, 3, []));
        Assert.Equal(("1 of 3 servers didn't start", "A: no"), ServerActions.Summary(ServerJob.Start, 2, ["A: no"]));
        Assert.Equal(("1 of 1 server wasn't backed up", "A: no"), ServerActions.Summary(ServerJob.BackUp, 0, ["A: no"]));
        Assert.Equal(("2 of 2 servers weren't backed up", "A: no\nB: no"), ServerActions.Summary(ServerJob.BackUp, 0, ["A: no", "B: no"]));
    }

    [Fact]
    public void ProgressSaysHowFarItIs()
    {
        Assert.Equal("Downloading… 40%", new ProvisionProgress("download", "Downloading…", 40).Line);
        Assert.Equal("Server ready", new ProvisionProgress("done", "Server ready", 100).Line);
        Assert.Equal("Unpacking", new ProvisionProgress("unpack", "Unpacking").Line);
    }

    [Fact]
    public void MemoryIsWrittenTheSameEverywhere()
    {
        var was = System.Globalization.CultureInfo.CurrentCulture;
        try { System.Globalization.CultureInfo.CurrentCulture = new("it-IT"); Assert.Equal("4.5 GB", RamAdvisor.Gb(4608)); Assert.Equal("4 GB", RamAdvisor.Gb(4096)); }
        finally { System.Globalization.CultureInfo.CurrentCulture = was; }
    }

    [Fact]
    public void AddressAndPlayersComeFromTheServersOwnFiles()
    {
        using var t = new TempDir();
        ServerItemViewModel.Limits Read(ServerType type, string file, string text)
        {
            var dir = Path.Combine(t.Path, Guid.NewGuid().ToString()); Directory.CreateDirectory(dir);
            File.WriteAllText(Path.Combine(dir, file), text);
            return ServerItemViewModel.Limits.Read(new ServerRecord { Name = "x", Path = dir, ServerType = type, LaunchTarget = "server.jar" }) with { LanIp = null };
        }
        Assert.Equal(new(25570, 12, null), Read(ServerType.Paper, "server.properties", "server-port=25570\nmax-players=12\n"));
        Assert.Equal(new(25565, null, null), Read(ServerType.Paper, "server.properties", "motd=hi\n"));
        Assert.Equal(new(19132, null, null), Read(ServerType.Bedrock, "server.properties", "motd=hi\n"));
        Assert.Equal(new(25565, 7, null), Read(ServerType.OmniHost, PumpkinConfig.FileName, PumpkinConfig.Render(new() { MaxPlayers = 7 })));
        Assert.Equal(new(7790, null, null), Read(ServerType.Terraria, "serverconfig.txt", "maxplayers=8\nport=7790\n"));
        Assert.Equal(new(30121, null, null), Read(ServerType.FiveM, "server.cfg", "# x\nendpoint_add_tcp \"0.0.0.0:30121\"\n"));
        Assert.Equal(new(7777, null, null), Read(ServerType.Terraria, "other.txt", ""));
        Assert.Equal(new(25565, null, null), ServerItemViewModel.Limits.Read(new ServerRecord { Name = "x", Path = Path.Combine(t.Path, "gone"), ServerType = ServerType.Paper, LaunchTarget = "x" }) with { LanIp = null });
    }

    [Theory]
    [InlineData(ServerType.Terraria)] [InlineData(ServerType.FiveM)] [InlineData(ServerType.OmniHost)] [InlineData(ServerType.Bedrock)]
    public async Task ServersThatDontUseJavaAreNotAskedForIt(ServerType type) =>
        Assert.Null(await JavaCheck.CheckAsync(new ServerRecord { Name = "x", Path = "/nowhere", ServerType = type, LaunchTarget = "x", JavaPath = "/no/java/here" }));

    /// <summary>Avalonia bends a smooth curve (s) the wrong way when no curve came before it. Written as c 0 0 … it is right in both apps.</summary>
    [Fact]
    public void IconsHaveNoSmoothCurveWithoutACurveBeforeIt()
    {
        foreach (var (name, path) in IconData.Paths.Concat(IconDataExtra.Paths))
        {
            var before = ' ';
            foreach (Match m in Regex.Matches(path, "[A-Za-z]"))
            {
                if (m.Value is "s" or "S") Assert.True(before is 'c' or 'C' or 's' or 'S', name);
                before = m.Value[0];
            }
        }
    }
}

/// <summary>The sidebar and the Overview in a real window: what a click, a key and a tick do.</summary>
public class HomeTests
{
    sealed class Home : IDisposable
    {
        public readonly TempDir Dir;
        public readonly MainWindow Window;
        public readonly FakeDialogs Dialogs = new();
        public MainViewModel Main => (MainViewModel)Window.DataContext!;
        public List<ServerItemViewModel> Servers => [.. Main.Servers];

        public Home(int count = 3, double w = 1180, double h = 780, Action? before = null)
        {
            Dir = HomePictures.Home(count);
            before?.Invoke();
            CraftPanel.App.Services.Dialogs.Current = Dialogs;
            Palette.Dark.Apply(Application.Current!);
            Window = new MainWindow { Width = w, Height = h };
            CraftPanel.App.Services.Dialogs.Current = Dialogs;
            Window.Show(); Shot.Settle(300);
        }

        public T Find<T>(Func<T, bool> which) where T : Control => Window.GetVisualDescendants().OfType<T>().First(c => c.IsEffectivelyVisible && which(c));
        public IEnumerable<T> All<T>() where T : Control => Window.GetVisualDescendants().OfType<T>().Where(c => c.IsEffectivelyVisible);
        public Border Card(int i) => Find<Border>(b => b.Classes.Contains("servercard") && b.DataContext == Servers[i]);
        public Button CardButton(int i, string words) => Card(i).GetVisualDescendants().OfType<Button>().First(b => b.IsEffectivelyVisible && b.GetVisualDescendants().OfType<TextBlock>().Any(t => t.IsEffectivelyVisible && t.Text == words));
        public CheckBox Tick(int i) => Card(i).GetVisualDescendants().OfType<CheckBox>().First();
        public Rect Where(Visual v) => new(v.TranslatePoint(default, Window)!.Value, v.Bounds.Size);
        public void Click(Visual v, MouseButton button = MouseButton.Left) => ClickAt(Where(v).Center, button);
        public void ClickAt(Point p, MouseButton button = MouseButton.Left) { Window.MouseMove(p); Window.MouseDown(p, button); Window.MouseUp(p, button); Shot.Settle(60); }
        public void Dispose() { Window.Close(); Dir.Dispose(); ToastService.Shared.Clear(); }
    }

    [AvaloniaFact]
    public void AClickOnACardOpensTheServerButItsButtonsAndBoxDoTheirOwnWork()
    {
        using var home = new Home(before: () => AppServices.Store.All[1].ServerType = ServerType.Terraria);      // starts nothing: there is no program in the folder
        home.Click(home.Tick(1));
        Assert.True(home.Servers[1].Ticked); Assert.True(home.Main.OnOverview);
        home.Click(home.CardButton(1, "Start"));
        Assert.True(Shot.Until(() => ToastService.Shared.Current is { IsBad: true }), "a start that fails has to say so");
        Assert.Equal("Couldn't start Survival SMP", ToastService.Shared.Current!.Title);
        Assert.True(home.Main.OnOverview);
        home.ClickAt(home.Where(home.Card(1)).TopLeft + new Point(60, 100));     // an empty spot of the card
        Assert.Equal(home.Servers[1], home.Main.Selected);
    }

    [AvaloniaFact]
    public void TheAddressCanBeSelectedWithoutLeavingThePage()
    {
        using var home = new Home();
        home.Click(home.Find<SelectableTextBlock>(t => t.Text == home.Servers[0].Address));
        Assert.True(home.Main.OnOverview);
    }

    [AvaloniaFact]
    public void ACrashedServerOpensItsConsole()
    {
        using var home = new Home();
        home.Main.Open(home.Servers[2].Id, ServerSection.Players); home.Main.ShowOverviewCommand.Execute(null); Shot.Settle(100);
        home.Click(home.CardButton(2, "See why"));
        Assert.Equal(ServerSection.Console, Assert.IsType<ServerDetailViewModel>(home.Main.Content).Current);
        home.Main.Open(home.Servers[2].Id, ServerSection.Players); home.Main.ShowOverviewCommand.Execute(null); Shot.Settle(100);
        home.Click(home.Find<Button>(b => b.Content as string == "See what happened"));
        Assert.Equal(ServerSection.Console, Assert.IsType<ServerDetailViewModel>(home.Main.Content).Current);
    }

    [AvaloniaFact]
    public void EverythingOnACardWorksWithTheKeyboard()
    {
        using var home = new Home();
        var box = home.Tick(0);
        box.Focus(NavigationMethod.Tab); home.Window.KeyPressQwerty(PhysicalKey.Space, RawInputModifiers.None); home.Window.KeyReleaseQwerty(PhysicalKey.Space, RawInputModifiers.None);
        Assert.True(home.Servers[0].Ticked);
        home.CardButton(0, "Open").Focus(NavigationMethod.Tab); home.Window.KeyPressQwerty(PhysicalKey.Enter, RawInputModifiers.None); home.Window.KeyReleaseQwerty(PhysicalKey.Enter, RawInputModifiers.None);
        Assert.Equal(home.Servers[0], home.Main.Selected);
    }

    [AvaloniaFact]
    public void TabGoesDownTheSidebarInTheOrderItIsRead()
    {
        using var home = new Home();
        home.Find<Button>(b => AutomationProperties.GetName(b) == "More ways to add a server").Focus(NavigationMethod.Tab);
        var seen = new List<string?>();
        for (var i = 0; i < 6; i++)
        {
            home.Window.KeyPressQwerty(PhysicalKey.Tab, RawInputModifiers.None);
            seen.Add(TopLevel.GetTopLevel(home.Window)!.FocusManager!.GetFocusedElement() is Control c ? AutomationProperties.GetName(c) : null);
        }
        Assert.Equal(["Overview", "Play Minecraft", "MCServ, Fabric · 26.2, Running, 1 of 20 players online", "Help & tutorials", "Report an issue", "Settings"], seen);
    }

    [AvaloniaFact]
    public void TheBarDoesOnlyWhatFitsTheTickedServers()
    {
        using var home = new Home();
        var page = home.Main.Overview;
        Assert.Null(page.Bar);
        home.Click(home.Tick(1));
        Assert.Equal("1 selected", page.TickedText);
        Assert.True(page.StartTickedCommand.CanExecute(null)); Assert.False(page.StopTickedCommand.CanExecute(null));     // it is off
        home.Click(home.Tick(0)); Shot.Settle(400);
        Assert.Equal("2 selected", page.TickedText);
        Assert.True(page.StopTickedCommand.CanExecute(null));
        // the page can scroll far enough to show the last card above the bar
        Assert.Equal(92, home.Find<StackPanel>(p => p.Name == "Page").Margin.Bottom);
        home.Click(home.Find<Button>(b => ToolTip.GetTip(b) as string == "Clear the selection"));
        Assert.Null(page.Bar); Assert.DoesNotContain(home.Servers, s => s.Ticked);
        Assert.Equal("2 selected", page.TickedText);      // while it slides away it must not say "0 selected"
    }

    [AvaloniaFact]
    public void BackingUpSeveralSaysItOnceAndKeepsTheTicks()
    {
        using var home = new Home();
        var page = home.Main.Overview;
        home.Servers[1].Ticked = home.Servers[2].Ticked = true;
        Shot.Settle(400);
        home.Click(home.Find<Button>(b => b.Content as string == "Back up"));
        Assert.True(Shot.Until(() => ToastService.Shared.Current?.Title == "2 servers backed up", 15000), ToastService.Shared.Current?.Title + " " + ToastService.Shared.Current?.Subtitle);
        Assert.Equal(2, home.Servers.Count(s => s.Ticked));
        Assert.True(page.BackUpTickedCommand.CanExecute(null));
        Shot.Settle(600);
        // the notice stands above the bar, not on it
        var toast = home.Where(home.Find<ToastView>(v => v.Bounds.Height > 0));
        var bar = home.Where(home.Find<Border>(b => b.Classes.Contains("bulkbar")));
        Assert.True(toast.Bottom <= bar.Top, $"{toast} {bar}");
        Shot.Save(home.Window, "home-bar-notice");
    }

    [AvaloniaFact]
    public void WhatWasTickedIsForgottenWhenThePageOrTheServerIsLeft()
    {
        using var home = new Home(2);
        home.Servers[1].Ticked = true;
        home.Main.Open(home.Servers[0].Id);
        Assert.False(home.Servers[1].Ticked);
        home.Main.ShowOverviewCommand.Execute(null);
        home.Servers[0].Ticked = true;
        Assert.NotNull(home.Main.Overview.Bar);
        AppServices.Store.Remove(home.Servers[1].Id); Shot.Settle(100);
        Assert.Single(home.Main.Servers);
        Assert.Null(home.Main.Overview.Bar);          // one server alone has no box, so nothing may stay chosen
        Assert.False(home.Tick(0).IsEffectivelyVisible);
        Assert.False(home.Servers[0].Ticked); Assert.DoesNotContain("ticked", home.Card(0).Classes);
        Assert.Contains("wide", home.Card(0).Classes);
    }

    [AvaloniaFact]
    public void TheRightClickMenuFitsTheServer()
    {
        using var home = new Home();
        List<(string Text, bool Enabled)> Menu(int i)
        {
            var row = home.Find<ListBoxItem>(r => r.DataContext == home.Servers[i]);
            home.Click(row, MouseButton.Right);
            Assert.True(home.Window.TryFindResource("ServerMenu", out var m));
            var menu = Assert.IsType<ContextMenu>(m);
            Assert.True(menu.IsOpen);
            var items = menu.Items.OfType<MenuItem>().Where(x => x.IsVisible).Select(x => ((string)x.Header!, x.IsEffectivelyEnabled)).ToList();
            menu.Close(); Shot.Settle(30);
            return items;
        }
        Assert.Equal([("Stop", true), ("Open", true), ("Move to OMNIHost…", false), ("Show folder", true), ("Copy folder path", true), ("Remove from OMNIServers…", false)], Menu(0));
        Assert.Equal([("Start", true), ("Open", true), ("Move to OMNIHost…", true), ("Show folder", true), ("Copy folder path", true), ("Remove from OMNIServers…", true)], Menu(1));
        Assert.True(home.Main.OnOverview, "a right click opens the menu, not the server");
        // it is one menu for all rows, so it has to act on the row it was opened from
        void Choose(int i, string words)
        {
            home.Click(home.Find<ListBoxItem>(r => r.DataContext == home.Servers[i]), MouseButton.Right);
            var menu = (ContextMenu)home.Window.FindResource("ServerMenu")!;
            menu.Items.OfType<MenuItem>().First(x => x.IsVisible && (string)x.Header! == words).RaiseEvent(new Avalonia.Interactivity.RoutedEventArgs(MenuItem.ClickEvent));
            menu.Close(); Shot.Settle(30);
        }
        Choose(0, "Copy folder path"); Choose(1, "Copy folder path"); Choose(2, "Show folder");
        Assert.Equal([home.Servers[0].Record.Path, home.Servers[1].Record.Path], home.Dialogs.Copied);
        Assert.Equal([home.Servers[2].Record.Path], home.Dialogs.OpenedFolders);
        Choose(1, "Remove from OMNIServers…");       // answered with Cancel
        Assert.Equal("Remove Survival SMP?", home.Dialogs.Asked.Single().Title); Assert.Equal(3, home.Servers.Count);
        home.Dialogs.Confirms.Enqueue(true);
        var gone = home.Servers[2]; Choose(2, "Remove from OMNIServers…");
        Assert.True(Shot.Until(() => home.Servers.Count == 2)); Assert.DoesNotContain(gone, home.Servers); Assert.True(Directory.Exists(gone.Record.Path));
        // the same menu with the keyboard, from the chosen row
        home.Main.Open(home.Servers[1].Id); Shot.Settle(100);
        home.Find<ListBoxItem>(r => r.DataContext == home.Servers[1]).Focus(NavigationMethod.Tab);
        home.Window.KeyPressQwerty(PhysicalKey.ContextMenu, RawInputModifiers.None); home.Window.KeyReleaseQwerty(PhysicalKey.ContextMenu, RawInputModifiers.None); Shot.Settle(60);
        Assert.True(((ContextMenu)home.Window.FindResource("ServerMenu")!).IsOpen);
        ((ContextMenu)home.Window.FindResource("ServerMenu")!).Close();
    }

    [AvaloniaFact]
    public void TheRowOfTheOpenServerIsThePill()
    {
        using var home = new Home();
        home.Main.Open(home.Servers[1].Id); Shot.Settle(500);
        var rows = home.All<ListBoxItem>().Where(r => r.DataContext is ServerItemViewModel).ToList();
        Assert.Equal([new(20, 20, 14, 14), new(23), new(14, 14, 20, 20)], rows.Select(r => r.CornerRadius));
        Assert.All(rows, r => Assert.Equal(new Size(220, 46), r.Bounds.Size));
        Assert.Equal([49.0, 49.0], rows.Zip(rows.Skip(1), (a, b) => home.Where(b).Y - home.Where(a).Y));
        Assert.False(home.Find<SideRow>(r => r.Text == "Overview").On);
        // clicking the row of a server opens it
        home.Click(rows[2]);
        Assert.Equal(home.Servers[2], home.Main.Selected);
    }

    [AvaloniaFact]
    public void ANarrowWindowLosesNothing()
    {
        using var home = new Home(w: 900, h: 600);
        var tiles = home.All<Border>().Where(b => b.Classes.Contains("stat")).Select(home.Where).ToList();
        Assert.Equal(4, tiles.Count);
        Assert.Equal(tiles[0].Y, tiles[1].Y); Assert.Equal(tiles[2].Y, tiles[3].Y); Assert.True(tiles[2].Y > tiles[0].Y);
        Assert.Equal(24, home.Find<StackPanel>(p => p.Name == "Page").Margin.Left);
        // no text is cut off except the names, which show the whole name as a tooltip
        foreach (var b in home.All<Button>().Where(b => b.FindAncestorOfType<OverviewView>() is not null))
            foreach (var t in b.GetVisualDescendants().OfType<TextBlock>().Where(t => t.IsEffectivelyVisible))
                Assert.True(t.TextLayout.WidthIncludingTrailingWhitespace <= t.Bounds.Width + 1, t.Text);
    }

    [AvaloniaFact]
    public void ScreenReadersHearWhatTheEyeSees()
    {
        using var home = new Home();
        Assert.Equal("Modded, NeoForge · 1.21.1, Crashed", AutomationProperties.GetName(home.Card(2)));
        Assert.Equal("Select MCServ", AutomationProperties.GetName(home.Tick(0)));
        Assert.Equal("1 server running", AutomationProperties.GetName(home.Find<Badge>(b => b.Text == "1")));
        home.Main.SidebarCollapsed = true; Shot.Settle(100);
        foreach (var b in home.All<Button>().Where(b => b.FindAncestorOfType<OverviewView>() is null))
        {
            var name = ControlAutomationPeer.CreatePeerForElement(b).GetName();
            Assert.False(string.IsNullOrWhiteSpace(name), b.GetType().Name + " without a name: " + ToolTip.GetTip(b));
        }
    }

    [AvaloniaFact]
    public void ThePageFollowsAServerWhileItIsOpen()
    {
        using var home = new Home(2, before: () => AppServices.Processes.Runtime(AppServices.Store.All[0].Id).ForceStateForTest(ServerStatus.Stopped));
        var page = home.Main.Overview;
        var rt = home.Servers[1].Runtime;
        List<string> Words() => [.. home.All<TextBlock>().Select(t => t.Text ?? "")];
        home.Servers[1].Ticked = true;
        Assert.Equal("0 of 2 servers running", page.Greeting);
        Assert.False(page.StopTickedCommand.CanExecute(null)); Assert.False(page.StopAllCommand.CanExecute(null));
        Assert.DoesNotContain(home.All<Badge>(), b => AutomationProperties.GetName(b) == "1 server running");

        rt.ForceStateForTest(ServerStatus.Running, startedAt: DateTime.Now.AddSeconds(-65)); Shot.Settle(300);
        Assert.Contains("1 of 2 servers running", Words());
        Assert.Equal(1, page.Running); Assert.Equal("6", page.UsedGb);
        Assert.True(page.StopTickedCommand.CanExecute(null)); Assert.False(page.StartTickedCommand.CanExecute(null)); Assert.True(page.StartAllCommand.CanExecute(null));
        Assert.Contains(home.All<Badge>(), b => AutomationProperties.GetName(b) == "1 server running");
        Assert.NotNull(home.CardButton(1, "Stop"));
        Assert.Contains("1m", home.Servers[1].Uptime);
        rt.Push(LogStream.Stdout, "[12:00:01] [Server thread/INFO]: Alex joined the game"); Shot.Settle(100);
        Assert.Equal(1, page.PlayersOnline); Assert.Contains("1/20", Words());

        rt.ForceStateForTest(ServerStatus.Stopping); Shot.Settle(100);
        Assert.False(home.CardButton(1, "Stopping…").IsEffectivelyEnabled); Assert.False(page.StopAllCommand.CanExecute(null));

        rt.ForceStateForTest(ServerStatus.Crashed); Shot.Settle(300);
        Assert.Contains("Survival SMP crashed", Words()); Assert.Contains("0 of 2 servers running", Words());
        Assert.Equal(2, Words().Count(w => w == "Crashed"));        // in the sidebar and on the card
        Assert.NotNull(home.CardButton(1, "See why")); Assert.True(page.StartTickedCommand.CanExecute(null)); Assert.False(page.StopTickedCommand.CanExecute(null));

        rt.ForceStateForTest(ServerStatus.Running); Shot.Settle(300);
        Assert.False(page.HasCrashed); Assert.DoesNotContain("Survival SMP crashed", Words());
    }

    [AvaloniaFact]
    public void StartAllLeavesTheTicksAlone()
    {
        using var home = new Home(2, before: () => { foreach (var r in AppServices.Store.All) { r.ServerType = ServerType.Terraria; AppServices.Processes.Runtime(r.Id).ForceStateForTest(ServerStatus.Stopped); } });
        home.Servers[0].Ticked = true; Shot.Settle(100);
        home.Main.Overview.StartAllCommand.Execute(null);
        Assert.True(Shot.Until(() => ToastService.Shared.Current is { IsBad: true }));
        Assert.Equal("2 of 2 servers didn't start", ToastService.Shared.Current!.Title);
        Assert.True(home.Servers[0].Ticked);
        Assert.True(home.Main.Overview.StartAllCommand.CanExecute(null));
    }

    /// <summary>What the mouse and the Tab key show: looked at by eye, and the ring must not be cut off by the list.</summary>
    [AvaloniaFact]
    public void PicturesOfHoverAndFocus()
    {
        foreach (var collapsed in new[] { false, true })
        {
            using var home = new Home();
            home.Main.SidebarCollapsed = collapsed; Shot.Settle(300);
            var name = collapsed ? "home-focus-rail" : "home-focus";
            home.Window.MouseMove(home.Where(home.Card(1)).Center);
            home.Find<ListBoxItem>(r => r.DataContext == home.Servers[1]).Focus(NavigationMethod.Tab);
            Shot.Save(home.Window, name + "-server");
            home.Window.MouseMove(home.Where(home.Find<ListBoxItem>(r => r.DataContext == home.Servers[2])).Center);
            home.Find<SideRow>(r => r.Text == "Play Minecraft").Focus(NavigationMethod.Tab);
            Shot.Save(home.Window, name + "-place");
            home.Window.MouseMove(home.Where(home.Find<SideRow>(r => r.Text == "Settings")).Center);
            home.Tick(0).Focus(NavigationMethod.Tab);
            Shot.Save(home.Window, name + "-box");
        }
    }
}
