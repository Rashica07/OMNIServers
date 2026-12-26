using System.Text.RegularExpressions;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.Media;
using Avalonia.VisualTree;
using CraftPanel.App.Controls;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core;
using CraftPanel.Core.Backups;
using CraftPanel.Core.Network;
using Xunit;

namespace CraftPanel.Tests;

/// <summary>Phase 6 (docs/design.md): the frame and words of the server pages and Settings, at their smallest size.</summary>
public class PageTests : IDisposable
{
    readonly Func<string, ServerType, string, string, string?, string?, int, CancellationToken, Task<CraftPanel.Core.Addons.ModrinthSearchResult>> _search = AddonsViewModel.Search;

    /// <summary>The Add-ons page searches as it opens: here the answer is made up, nothing goes on the internet.</summary>
    public PageTests() => AddonsViewModel.Search = (_, _, _, _, _, _, _, _) => Task.FromResult(new CraftPanel.Core.Addons.ModrinthSearchResult(
    [
        new("a", "a", "An add-on with a name long enough to run into the button beside it, and on", "What it does, said at some length so that it has to wrap onto a second line.", 117_600_000, null, "mod", [], false, true, "required", "required"),
        new("b", "b", "Installed one", "Already there.", 900, null, "mod", [], true, false, "required", "required"),
    ], 2));

    public void Dispose() => AddonsViewModel.Search = _search;

    const double SmallWidth = 620, SmallHeight = 560;          // the page beside the sidebar of the smallest main window

    static string Views([System.Runtime.CompilerServices.CallerFilePath] string here = "") =>
        Path.GetFullPath(Path.Combine(Path.GetDirectoryName(here)!, "../../src/CraftPanel.App/Views"));

    static List<string> Words(Window w) => [.. w.GetVisualDescendants().OfType<TextBlock>().Where(t => t.IsEffectivelyVisible).Select(t => t.Text ?? "")];

    static IBrush? Solid() => Application.Current!.TryGetResource("Cp.Solid", Application.Current.ActualThemeVariant, out var b) ? b as IBrush : null;

    /// <summary>A picture of the whole page, to look at what is below the fold.</summary>
    static void Tall(Window w, string name)
    {
        w.Height = 2900; Shot.Settle(200);
        LayoutRules.NothingSticksOut(w, name);
        Shot.Save(w, name);
    }

    /// <summary>Something in every list, so the rows are laid out and not only the empty boxes.</summary>
    static void Fill(ServerRecord rec)
    {
        var dir = rec.Path;
        foreach (var world in new[] { "world", "A very long world name that somebody typed in full" })
        {
            Directory.CreateDirectory(Path.Combine(dir, world, "region"));
            File.WriteAllText(Path.Combine(dir, world, "level.dat"), "x");
        }
        var mods = Path.Combine(dir, rec.ServerType == ServerType.Paper ? "plugins" : "mods"); Directory.CreateDirectory(mods);
        File.WriteAllText(Path.Combine(mods, "a-plugin-with-a-really-long-file-name-that-goes-on-and-on-1.21.1-build.42.jar"), "x");
        File.WriteAllText(Path.Combine(dir, "ops.json"), "[{\"name\":\"SixteenLetterNam\",\"level\":4}]");
        File.WriteAllText(Path.Combine(dir, "whitelist.json"), "[{\"name\":\"Steve\"}]");
        File.WriteAllText(Path.Combine(dir, "banned-players.json"), "[{\"name\":\"Alex\",\"reason\":\"Took all the diamonds and then some\"}]");
        BackupManager.BackupNow(dir, "before the big update, the one everyone was waiting for", "manual");
        SnapshotManager.SnapshotNow(dir, "manual");
    }

    static Window ServerPage(ServerSection section, string theme, out MainViewModel main, int index = 1, bool fill = true)
    {
        main = new MainViewModel();
        var server = main.Servers[index];
        if (fill) Fill(server.Record);
        main.Open(server.Id);
        var page = (ServerDetailViewModel)main.Content;
        page.Select(section);
        var w = Shot.Host(new ServerDetailView { DataContext = page }, SmallWidth, SmallHeight, theme);
        w.Background = Solid();
        w.Show(); Shot.Settle(500);
        return w;
    }

    public static TheoryData<ServerSection> Sections() => [.. Enum.GetValues<ServerSection>().Where(s => s != ServerSection.Console)];

    [AvaloniaTheory]
    [MemberData(nameof(Sections))]
    public void EveryServerPageStaysInsideItsWindow(ServerSection section)
    {
        using var t = Shot.Seed();
        foreach (var theme in new[] { "dark", "light" })
        {
            // only a server with a mods folder has the Mods page: the Fabric one (0); everything else on the Paper one (1)
            var w = ServerPage(section, theme, out var main, section == ServerSection.Mods ? 0 : 1, fill: theme == "dark");
            Assert.Equal(section, ((ServerDetailViewModel)main.Content).Current);
            Shot.Save(w, $"page-{section}-{theme}");
            LayoutRules.NothingSticksOut(w, $"{section} ({theme})");
            LayoutRules.NothingOverlaps(w, $"{section} ({theme})");
            Tall(w, $"tall-{section}-{theme}");
            w.Close();
        }
        Palette.Make("dark").Apply(Application.Current!);
    }

    /// <summary>Bedrock and OMNIHost have cards of their own on two of the pages.</summary>
    [AvaloniaTheory]
    [InlineData(ServerType.Bedrock)] [InlineData(ServerType.OmniHost)] [InlineData(ServerType.Terraria)]
    public void TheOtherKindsOfServerStayInsideToo(ServerType type)
    {
        using var t = Shot.Seed();
        var rec = AppServices.Store.All[1];
        rec.ServerType = type; AppServices.Store.Update(rec);
        if (type == ServerType.OmniHost) File.WriteAllText(Path.Combine(rec.Path, CraftPanel.Core.Adapters.PumpkinConfig.FileName), CraftPanel.Core.Adapters.PumpkinConfig.Render(new()));
        foreach (var section in new[] { ServerSection.Network, ServerSection.Settings }.Where(s => s.AppliesTo(type)))
        {
            var w = ServerPage(section, "dark", out _, fill: false);
            Shot.Save(w, $"page-{section}-{type}");
            LayoutRules.NothingSticksOut(w, $"{section} ({type})");
            LayoutRules.NothingOverlaps(w, $"{section} ({type})");
            w.Close();
        }
    }

    [AvaloniaFact]
    public void PagesAreOneCentredColumnOf760()
    {
        using var t = Shot.Seed();
        foreach (var section in new[] { ServerSection.Worlds, ServerSection.Backups, ServerSection.Addons, ServerSection.Mods, ServerSection.Players, ServerSection.Network, ServerSection.Settings, ServerSection.Performance })
        {
            var main = new MainViewModel();
            main.Open(main.Servers[section == ServerSection.Mods ? 0 : 1].Id);
            var page = (ServerDetailViewModel)main.Content;
            page.Select(section);
            var w = Shot.Host(new ServerDetailView { DataContext = page }, 1400, 800, "dark");
            w.Show(); Shot.Settle(300);
            var column = w.GetVisualDescendants().OfType<StackPanel>().FirstOrDefault(p => p.Classes.Contains("page"));
            Assert.True(column is not null, $"{section} has no page column");
            Assert.Equal(section == ServerSection.Performance ? 900 : 760, column.Bounds.Width, 1.0);
            Assert.Equal(16, column.Spacing);
            var left = column.Bounds.Left; var right = ((Visual)column.Parent!).Bounds.Width - column.Bounds.Right;
            Assert.InRange(left - right, -20, 20);                 // centred (the scroll bar may take a few points)
            w.Close();
        }
    }

    [AvaloniaFact]
    public void TheLegendAndTheTimeButtonsOfTheGraphDoNotMeet()
    {
        using var t = Shot.Seed();
        var w = ServerPage(ServerSection.Performance, "dark", out _);
        var ranges = w.GetVisualDescendants().OfType<ItemsControl>().First(c => c.Name == "Ranges");
        var legend = w.GetVisualDescendants().OfType<StackPanel>().First(c => c.Name == "Legend");
        Rect On(Control c) => new(c.TranslatePoint(default, w)!.Value, c.Bounds.Size);
        Assert.False(On(ranges).Intersects(On(legend)));
        // every button of the picker shows its whole word
        foreach (var b in ranges.GetVisualDescendants().OfType<RadioButton>())
        {
            var words = b.GetVisualDescendants().OfType<TextBlock>().First();
            words.Measure(Size.Infinity);
            Assert.True(words.DesiredSize.Width <= b.Bounds.Width + 0.5, $"“{words.Text}” is cut: {words.DesiredSize.Width} in {b.Bounds.Width}");
        }
        // the picker stands against the right edge of the card, as on the Mac
        var head = w.GetVisualDescendants().OfType<Grid>().First(g => g.Name == "UsageHead");
        var last = ranges.GetVisualDescendants().OfType<RadioButton>().Max(b => On(b).Right);
        Assert.Equal(On(head).Right, last, 1.0);
        // a server that is off has nothing to measure, so there is no bar
        Assert.All(w.GetVisualDescendants().OfType<ProgressBar>().Where(p => p.Name is "CpuMeter" or "RamMeter"), p => Assert.Equal(0, p.Opacity));
        w.Close();
    }

    [AvaloniaFact]
    public void ARunningServerDrawsItsGraphAndBars()
    {
        using var t = Shot.Seed();
        var main = new MainViewModel();
        var server = main.Servers[1];
        server.Runtime.ForceStateForTest(CraftPanel.Core.Adapters.ServerStatus.Running, startedAt: DateTime.Now.AddMinutes(-4));
        AppServices.Metrics.Inject(server.Id, Enumerable.Range(0, 80).Select(i => new CraftPanel.Core.Runtime.MetricSample(
            DateTime.UtcNow.AddSeconds(-3 * (80 - i)), 2000 + i * 25, 30 + 25 * Math.Sin(i / 7.0))));
        main.Open(server.Id);
        var page = (ServerDetailViewModel)main.Content;
        page.Select(ServerSection.Performance);
        try
        {
            foreach (var theme in new[] { "dark", "light" })
            {
                var w = Shot.Host(new ServerDetailView { DataContext = page }, SmallWidth, 900, theme);
                w.Background = Solid();
                w.Show(); Shot.Settle(500);
                Assert.All(w.GetVisualDescendants().OfType<ProgressBar>().Where(p => p.Name is "CpuMeter" or "RamMeter"), p => Assert.Equal(1, p.Opacity));
                Assert.True(((PerformanceViewModel)page.Section!).HasData);
                LayoutRules.NothingSticksOut(w, $"Performance running ({theme})");
                Shot.Save(w, $"page-Performance-running-{theme}");
                w.Close();
            }
        }
        finally { server.Runtime.ForceStateForTest(CraftPanel.Core.Adapters.ServerStatus.Stopped); Palette.Make("dark").Apply(Application.Current!); }
    }

    [AvaloniaFact]
    public void WorldsHasTheCreateButtonAcrossTheColumnAndTheMacsEmptyWords()
    {
        using var t = Shot.Seed();
        var w = ServerPage(ServerSection.Worlds, "dark", out _, fill: false);
        var create = w.GetVisualDescendants().OfType<Button>().First(b => b.Name == "CreateWorld");
        var column = w.GetVisualDescendants().OfType<StackPanel>().First(p => p.Classes.Contains("page"));
        Assert.Equal(column.Bounds.Width, create.Bounds.Width, 1.0);
        Assert.Contains("Create New World…", Words(w));
        Assert.Contains("No worlds found.", Words(w));
        Assert.DoesNotContain(w.GetVisualDescendants().OfType<Skeleton>(), s => s.IsEffectivelyVisible);
        w.Close();
    }

    [AvaloniaFact]
    public async Task WhileTheWorldsAreReadTheListDoesNotSayThereAreNone()
    {
        using var t = Shot.Seed();
        var vm = new WorldsViewModel(new MainViewModel().Servers[1]);
        Assert.True(vm.Loading); Assert.False(vm.IsEmpty);
        await vm.Loaded;
        Assert.False(vm.Loading); Assert.True(vm.IsEmpty);

        Directory.Delete(AppServices.Store.All[1].Path, true);
        await vm.Reload();
        Assert.True(vm.HasLoadError); Assert.False(vm.IsEmpty);
    }

    [AvaloniaFact]
    public async Task TheEmptyListsSayTheMacsWords()
    {
        using var t = Shot.Seed();
        var w = ServerPage(ServerSection.Players, "dark", out _, fill: false);
        var words = Words(w);
        Assert.Contains("Nobody's online right now.", words);
        Assert.Contains("Nobody's joined yet.", words);
        Assert.Equal(3, words.Count(x => x == "None yet."));
        w.Close();

        AddonsViewModel.Search = (_, _, _, _, _, _, _, _) => Task.FromResult(new CraftPanel.Core.Addons.ModrinthSearchResult([], 0));
        var addons = new AddonsViewModel(new MainViewModel().Servers[1]);
        await Task.Delay(20); Shot.Settle(50);
        Assert.True(addons.NoResults);
        Assert.Equal("Search for plugins.", addons.NoResultsTitle);
        addons.Query = "nothing like it";
        Assert.Equal("No results.", addons.NoResultsTitle);
    }

    [AvaloniaFact]
    public void ModsAndFilesSayWhenTheFolderCannotBeRead()
    {
        using var t = Shot.Seed();
        var server = new MainViewModel().Servers[1];
        var files = new FilesViewModel(server);
        Assert.False(files.HasLoadError);
        // the mods folder can't be listed: a file stands where the folder belongs
        var modded = new MainViewModel().Servers[0];
        var mods = new ModsViewModel(modded);
        Assert.False(mods.HasLoadError);
        var folder = Path.Combine(modded.Record.Path, "mods");
        if (Directory.Exists(folder)) Directory.Delete(folder, true);
        Directory.CreateDirectory(folder);
        if (!OperatingSystem.IsWindows())
        {
            File.SetUnixFileMode(folder, UnixFileMode.None);
            try { mods.RetryCommand.Execute(null); Assert.True(mods.HasLoadError); }
            finally { File.SetUnixFileMode(folder, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute); }
        }
        Directory.Delete(server.Record.Path, true);
        files.RefreshCommand.Execute(null);
        Assert.True(files.HasLoadError); Assert.False(files.IsEmpty);
    }

    [AvaloniaFact]
    public void TheFilesRowHasWhereYouAreOnTheLeftAndTheButtonsOnTheRightAt24()
    {
        using var t = Shot.Seed();
        var w = ServerPage(ServerSection.Files, "dark", out _);
        var view = w.GetVisualDescendants().OfType<FilesView>().Single();
        double Left(Control c) => c.TranslatePoint(default, view)!.Value.X;
        double Middle(Control c) => c.TranslatePoint(default, view)!.Value.Y + c.Bounds.Height / 2;
        var buttons = view.GetVisualDescendants().OfType<Button>().Where(b => b.IsEffectivelyVisible && b.FindAncestorOfType<ListBox>() is null).ToList();
        var import = buttons.Single(b => b.Content as string == "Import");
        var newFolder = buttons.Single(b => b.Content as string == "New folder");
        Assert.Equal(Middle(newFolder), Middle(import), 1.0);
        Assert.Equal(24, buttons.Min(Left), 1.0);
        Assert.Equal(view.Bounds.Width - 24, buttons.Max(b => Left(b) + b.Bounds.Width), 1.0);
        var name = view.GetVisualDescendants().OfType<ListBox>().Single().GetVisualDescendants().OfType<CraftPanel.App.Controls.Icon>().First();
        Assert.Equal(24, Left(name), 1.0);
        w.Close();
    }

    [AvaloniaFact]
    public void OnASmallWindowAnOpenFileTakesThePage()
    {
        using var t = Shot.Seed();
        var w = ServerPage(ServerSection.Files, "dark", out var main);
        var files = (FilesViewModel)((ServerDetailViewModel)main.Content).Section!;
        files.OpenCommand.Execute(files.Entries.Single(e => e.Name == "server.properties"));
        Assert.True(Shot.Until(() => files.IsEditing)); Shot.Settle(200);
        var view = w.GetVisualDescendants().OfType<FilesView>().Single();
        var editor = view.FindControl<Border>("Editor")!;
        Assert.Equal(view.Bounds.Width, editor.Bounds.Width, 1.0);
        Shot.Save(w, "page-files-editing");
        LayoutRules.NothingSticksOut(w, "files, editing");
        files.CloseEditorCommand.Execute(null);
        Assert.True(Shot.Until(() => view.FindControl<Grid>("Browser")!.IsVisible));
        w.Close();
    }

    // ---- Settings -----------------------------------------------------------------------------

    public static TheoryData<SettingsTab> Tabs() => [.. Enum.GetValues<SettingsTab>()];

    static Window SettingsPage(SettingsTab tab, string theme, out AppSettingsViewModel vm)
    {
        vm = new AppSettingsViewModel();
        vm.Select(tab);
        var w = Shot.Host(new AppSettingsView { DataContext = vm }, SmallWidth, SmallHeight, theme);
        w.Background = Solid();
        w.Show(); Shot.Settle(400);
        return w;
    }

    [AvaloniaTheory]
    [MemberData(nameof(Tabs))]
    public void EverySettingsTabStaysInsideItsWindow(SettingsTab tab)
    {
        using var t = Shot.Seed();
        var list = AppSettingsViewModel.ListJava;
        AppSettingsViewModel.ListJava = () => Task.FromResult(new List<CraftPanel.Core.Java.JavaInfo> { new("/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home/bin/java", "openjdk 21", 21, true) });
        try
        {
            foreach (var theme in new[] { "dark", "light" })
            {
                var w = SettingsPage(tab, theme, out _);
                Shot.Save(w, $"settings-{tab}-{theme}");
                LayoutRules.NothingSticksOut(w, $"{tab} ({theme})");
                LayoutRules.NothingOverlaps(w, $"{tab} ({theme})");
                Tall(w, $"tall-settings-{tab}-{theme}");
                w.Close();
            }
        }
        finally { AppSettingsViewModel.ListJava = list; Palette.Make("dark").Apply(Application.Current!); }
    }

    [AvaloniaFact]
    public void TheSettingsPagesAreInTheMacsOrderAndAreRowsOfTheSideList()
    {
        using var t = Shot.Seed();
        var w = SettingsPage(SettingsTab.General, "dark", out var vm);
        string[] order = ["General", "Privacy", "Account", "Updates", "Java", "Backups", "Diagnostics", "About"];
        Assert.Equal(order, vm.Tabs.Select(x => x.Tab.ToString()));
        var rows = w.GetVisualDescendants().OfType<SideList>().Single(l => l.Name == "Pages").Children.OfType<SideRow>().ToList();
        Assert.Equal(order, rows.Select(r => r.Text));
        Assert.All(rows, r => Assert.Equal(40, r.Bounds.Height, 0.5));
        Assert.True(rows[0].On);
        w.Close();
    }

    [AvaloniaFact]
    public void PrivacySaysWhatDesignSays()
    {
        using var t = Shot.Seed();
        var w = SettingsPage(SettingsTab.Privacy, "dark", out var vm);
        foreach (var words in new[] { "Opening servers to the internet", "Downloading and running servers", "Minecraft's EULA", "Updates",
            "OMNIServers downloads server files, and Java if it is missing, and runs them on this computer." })
            Assert.Contains(words, Words(w));
        Assert.Contains("Not asked: you already had a server.", Words(w));
        w.Close();
    }

    [Theory]
    [InlineData(false, false, "Asked when you make your first server.")]
    [InlineData(false, true, "Not asked: you already had a server.")]
    [InlineData(true, false, "You allowed this.")]
    [InlineData(true, true, "You allowed this.")]
    public void TheDownloadAnswerIsSaidInTheMacsWords(bool allowed, bool hasServers, string words)
    {
        Assert.Equal(words, CreatePermission.Status(allowed, hasServers));
        Assert.Equal(allowed, CreatePermission.Allowed(new AppSettings { CreateAllowed = allowed }));
    }

    [Fact]
    public void TheTunnelQuestionPointsAtPrivacy() => Assert.EndsWith("You can change it in Settings, Privacy.", PermissionRules.Message);

    // ---- "Open port N on your router?" --------------------------------------------------------

    sealed class Router : IDisposable
    {
        readonly Func<IReadOnlyList<PortRule>, string, Task<string>> _forward = NetworkViewModel.ForwardPorts;
        readonly Func<IReadOnlyList<PortRule>, Task> _remove = NetworkViewModel.RemovePorts;
        readonly Func<IReadOnlyList<PortRule>, Task<(bool, bool)>> _status = NetworkViewModel.PortStatus;
        public int Forwarded;
        public bool Mapped;
        public Router()
        {
            NetworkViewModel.ForwardPorts = (rules, _) => { Forwarded++; return Task.FromResult($"203.0.113.7:{rules[0].Port}"); };
            NetworkViewModel.RemovePorts = _ => Task.CompletedTask;
            NetworkViewModel.PortStatus = _ => Task.FromResult((true, Mapped));
        }
        public void Dispose() { NetworkViewModel.ForwardPorts = _forward; NetworkViewModel.RemovePorts = _remove; NetworkViewModel.PortStatus = _status; }
    }

    [Fact]
    public void ThePortQuestionIsTheMacs()
    {
        Assert.Equal("Open port 25565 on your router?", PortPermission.Title(25565));
        Assert.Equal("OMNIServers asks your router to send that port to this computer, so friends anywhere can reach the server.", PortPermission.Message);
        var mac = Path.GetFullPath(Path.Combine(Views(), "../../../../mac/craftpanel-Swift/craftpanel-Swift/Core/PagePermission.swift"));
        if (File.Exists(mac)) Assert.Contains($"\"{PortPermission.Message}\"", File.ReadAllText(mac));
    }

    [AvaloniaFact]
    public void ThePortWindowStartsOnDontAllow()
    {
        var q = CraftPanel.App.Services.DialogService.PortQuestion(25565);
        q.Show(); Shot.Settle(200);
        Assert.Equal(["Don’t allow", "Allow"], q.Buttons.Select(b => (string)b.Content!));
        Assert.True(q.Buttons[0].IsFocused);
        Assert.Contains("primary", q.Buttons[1].Classes);
        Assert.Contains("Open port 25565 on your router?", Words(q));
        Shot.Save(q, "window-port-question");
        q.Close();
        Assert.Equal(0, q.Given);
    }

    [AvaloniaFact]
    public async Task APortIsOnlyOpenedAfterAllowAndAskedOncePerPort()
    {
        using var t = Shot.Seed(); using var router = new Router();
        var dialogs = new FakeDialogs(); Dialogs.Current = dialogs;
        var vm = new NetworkViewModel(new MainViewModel().Servers[1]);
        async Task Press() { vm.UpnpForwardCommand.Execute(null); await Task.Delay(30); Shot.Settle(50); }

        Assert.Empty(dialogs.PortsAsked);                                  // opening the page asks nothing
        await Press();                                                     // Don't allow
        Assert.Equal([25565], dialogs.PortsAsked); Assert.Equal(0, router.Forwarded); Assert.Equal("", vm.UpnpStatus);
        dialogs.PortReplies.Enqueue(true);
        await Press();
        Assert.Equal(1, router.Forwarded); Assert.Contains("forwarded", vm.UpnpStatus);
        await Press();
        Assert.Equal(2, router.Forwarded); Assert.Equal(2, dialogs.PortsAsked.Count);       // remembered
        Assert.Equal([25565], AppSettings.Load(Path.Combine(t.Path, "settings.json")).RouterPortsAllowed);
        Assert.False(PortPermission.Allowed(AppServices.Settings, 25566));
    }

    [AvaloniaFact]
    public async Task APortThatIsAlreadyOpenCountsAsAnswered()
    {
        using var t = Shot.Seed(); using var router = new Router { Mapped = true };
        var dialogs = new FakeDialogs(); Dialogs.Current = dialogs;
        var vm = new NetworkViewModel(new MainViewModel().Servers[1]);
        vm.UpnpCheckCommand.Execute(null); await Task.Delay(30); Shot.Settle(50);
        vm.UpnpForwardCommand.Execute(null); await Task.Delay(30); Shot.Settle(50);
        Assert.Empty(dialogs.PortsAsked); Assert.Equal(1, router.Forwarded);
    }

    [AvaloniaFact]
    public async Task TheBedrockPortIsAskedAboutToo()
    {
        using var t = Shot.Seed(); using var router = new Router();
        var dialogs = new FakeDialogs(); Dialogs.Current = dialogs;
        var vm = new NetworkViewModel(new MainViewModel().Servers[1]);
        async Task Press() { vm.ForwardBedrockCommand.Execute(null); await Task.Delay(30); Shot.Settle(50); }
        await Press();
        Assert.Equal([vm.XpPort], dialogs.PortsAsked); Assert.Equal(0, router.Forwarded);
        dialogs.PortReplies.Enqueue(true);
        await Press();
        Assert.Equal(1, router.Forwarded); Assert.True(PortPermission.Allowed(AppServices.Settings, vm.XpPort));
    }

    // ---- schedule times -----------------------------------------------------------------------

    [Theory]
    [InlineData("9", "09:00")] [InlineData("9:5", "09:05")] [InlineData("09:05", "09:05")] [InlineData("0930", "09:30")] [InlineData("930", "09:30")] [InlineData(" 23:59 ", "23:59")]
    [InlineData("", null)] [InlineData("24:00", null)] [InlineData("12:60", null)] [InlineData("noon", null)] [InlineData("1:2:3", null)] [InlineData("12:", null)] [InlineData("12345", null)] [InlineData("-1", null)]
    public void ATimeIsReadAsTheMacReadsIt(string typed, string? read) => Assert.Equal(read, ScheduleTime.Read(typed));

    [AvaloniaFact]
    public void TheRestartTimeIsWrittenOutWhenTheFieldIsLeft()
    {
        using var t = Shot.Seed();
        var vm = new ServerSettingsViewModel(new MainViewModel().Servers[1]);
        vm.DailyRestartOn = true;
        vm.DailyRestartAt = "9"; vm.FinishDailyRestartAt();
        Assert.Equal("09:00", vm.DailyRestartAt);
        vm.DailyRestartAt = "lunch"; vm.FinishDailyRestartAt();
        Assert.Equal("09:00", vm.DailyRestartAt);                           // what can't be read goes back
        vm.DailyRestartAt = "0930";
        vm.SaveCommand.Execute(null); Shot.Settle(100);
        Assert.Equal("09:30", AppServices.Store.All[1].Schedule.DailyRestart);
    }

    // ---- Help ---------------------------------------------------------------------------------

    [AvaloniaFact]
    public void HelpIsSolidWith24AtTheSidesAndItsGuidesAreRows()
    {
        using var t = Shot.Seed();
        foreach (var theme in new[] { "dark", "light" })
        {
            var vm = new HelpViewModel("server.worlds", false, _ => { });
            var w = new HelpWindow(vm) { Width = 680, Height = 460 };
            Palette.Make(theme).Apply(Application.Current!);
            w.Show(); Shot.Settle(300);
            Assert.Equal(255, Assert.IsAssignableFrom<Avalonia.Media.ISolidColorBrush>(w.Background).Color.A);
            var list = w.GetVisualDescendants().OfType<ListBox>().Single(l => l.Name == "Guides");
            Assert.Equal(24, list.TranslatePoint(default, w)!.Value.X, 1.0);
            var rows = list.GetVisualDescendants().OfType<ListBoxItem>().ToList();
            Assert.True(rows.Count > 1);
            Assert.Equal(3, rows[1].Bounds.Top - rows[0].Bounds.Bottom, 0.5);
            Assert.True(rows[0].CornerRadius.TopLeft >= 20 && rows[0].CornerRadius.BottomLeft >= 20);      // chosen: a pill
            Shot.Save(w, $"help-{theme}");
            LayoutRules.NothingSticksOut(w, "Help");
            vm.ShowTourCommand.Execute(null); Shot.Settle(200);
            LayoutRules.NothingSticksOut(w, "Help, tour");
            w.Close();
        }
        Palette.Make("dark").Apply(Application.Current!);
    }

    // ---- sizes and colours come from the styles -----------------------------------------------

    /// <summary>Screens drawn in earlier steps of the design with sizes of their own. Nothing may be added here for a new one.</summary>
    static readonly Dictionary<string, string[]> Allowed = new()
    {
        ["CreateWizardWindow.axaml"] = ["11", "12", "14", "15", "24"],
        ["MainWindow.axaml"] = ["11", "14", "15.5", "17"],
        ["OverviewView.axaml"] = ["11", "14", "24", "26", "32"],
    };

    [Fact]
    public void IconsComeInTheDesignsSizes()
    {
        var found = Directory.EnumerateFiles(Views(), "*.axaml").Append(Path.Combine(Views(), "../Styles/Controls.axaml"))
            .SelectMany(f => Regex.Matches(File.ReadAllText(f), "<c:Icon\\b[^>]*>").SelectMany(icon => Regex.Matches(icon.Value, "\\s(?:Width|Height)=\"(\\d+)\""))
                .Where(m => m.Groups[1].Value is not ("12" or "14" or "16" or "18" or "20" or "28")).Select(m => $"{Path.GetFileName(f)}: {m.Value.Trim()}"))
            .ToList();
        Assert.True(found.Count == 0, string.Join("\n", found));
    }

    [Fact]
    public void NoViewWritesItsOwnTextSizeOrColour()
    {
        var found = new List<string>();
        foreach (var file in Directory.EnumerateFiles(Views(), "*.axaml"))
        {
            var name = Path.GetFileName(file);
            var text = File.ReadAllText(file);
            var allowed = Allowed.GetValueOrDefault(name, []);
            found.AddRange(Regex.Matches(text, "FontSize=\"(\\d[\\d.]*)\"").Where(m => !allowed.Contains(m.Groups[1].Value)).Select(m => $"{name}: {m.Value}"));
            found.AddRange(Regex.Matches(text, "(?:Foreground|Background|BorderBrush|Fill|Stroke|Color)=\"(?!\\{|Transparent\")[^\"]+\"").Select(m => $"{name}: {m.Value}"));
        }
        Assert.True(found.Count == 0, string.Join("\n", found));
    }
}
