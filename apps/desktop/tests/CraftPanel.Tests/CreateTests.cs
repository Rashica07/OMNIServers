using System.Text.RegularExpressions;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Input;
using Avalonia.Media.Transformation;
using Avalonia.VisualTree;
using CraftPanel.App.Controls;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core;
using CraftPanel.Core.Addons;
using Xunit;
using Step = CraftPanel.Core.CreateFlow.Step;

namespace CraftPanel.Tests;

/// <summary>
/// The "New server" window and the EULA, with the same cases as <c>CreateFlowTests.swift</c> of the Mac app. Nothing here
/// downloads or accepts anything: the makers are made up.
/// </summary>
public class CreateTests : IDisposable
{
    readonly TempDir _t = Shot.Seed(withServers: false);
    readonly FakeDialogs _asked = new();
    readonly List<CreateOrder> _orders = [];
    public CreateTests() => Dialogs.Current = _asked;
    public void Dispose() { _t.Dispose(); ToastService.Shared.Clear(); }

    string Folder => Path.Combine(_t.Path, "made");

    CreateWizardViewModel.Outside Outside(bool fail = false, bool mac = true, Func<Loader, CancellationToken, Task<List<VersionInfo>>>? versions = null) => new()
    {
        Versions = versions ?? ((_, _) => Task.FromResult<List<VersionInfo>>([new("26.4-rc-2", "snapshot"), new("26.3", "release"), new("1.21", "release")])),
        Packs = (q, _) => Task.FromResult<List<ModpackHit>>(q == "none" ? [] : [new("a", "Pack A", "", null, 1)]),
        Make = (o, _, _) =>
        {
            _orders.Add(o);
            if (!fail) return Task.FromResult(new ServerRecord { Name = o.Name, Path = o.Dir, ServerType = ServerType.Paper, LaunchTarget = "server.jar", McVersion = "26.3", RamMB = o.RamMB });
            Directory.CreateDirectory(o.Dir); File.WriteAllText(Path.Combine(o.Dir, "server.jar"), "half");
            throw new ProvisionException("It broke.");
        },
        Memory = () => new SystemMemory(65536, 40000, null, "", 10), Folder = Folder, Mac = mac,
    };

    static void Allow() => AppServices.Settings.CreateAllowed = true;

    /// <summary>At the Setup step, with everything but the EULA.</summary>
    static CreateWizardViewModel Ready(string choice, CreateWizardViewModel.Outside outside)
    {
        var m = new CreateWizardViewModel(WizardMode.Custom, outside) { Choice = choice };
        while (!m.Last) { if (m.Step == Step.Pack) m.Pack = m.Packs[0]; m.NextCommand.Execute(null); }
        m.RamMB = 4096;
        return m;
    }

    // ---- the EULA ---------------------------------------------------------------------------

    [Fact]
    public async Task NothingIsBuiltWithoutTheEula()
    {
        var dir = Path.Combine(_t.Path, "none");
        async Task Refuses(Func<Task> work)
        {
            Assert.Contains("EULA", (await Assert.ThrowsAsync<ProvisionException>(work)).Message);
            Assert.False(Directory.Exists(dir));
        }
        foreach (var loader in Enum.GetValues<Loader>()) await Refuses(() => Provisioner.CreateAsync(new CreateSpec(loader, "1.21", null, dir, "x", 1024, "java"), eulaAccepted: false));
        await Refuses(() => Modpacks.CreateAsync("x", dir, "x", 1024, "java", new HashSet<int>(), eulaAccepted: false));
        await Refuses(() => QuickServer.CreateAsync(AppServices.Store, "java", dir, eulaAccepted: false, progress: null));
        foreach (var id in CreateFlow.Groups.SelectMany(g => g.Choices).Select(c => c.Id).Where(CreateFlow.NeedsEula))
            await Refuses(() => ServerMaker.MakeAsync(new CreateOrder(id, "1.21", CreateFlow.GameModes[0], "x", "x", dir, 1024, "java", new(), new HashSet<int>(), EulaAccepted: false)));
    }

    [Fact]
    public void WhichServersNeedTheEula()
    {
        string All(Func<string, bool> which) => string.Join(" ", CreateFlow.Groups.SelectMany(g => g.Choices).Select(c => c.Id).Where(which));
        Assert.Equal("paper vanilla fabric neoforge forge bedrock gamemode modpack", All(CreateFlow.NeedsEula));
        Assert.Equal("paper vanilla fabric neoforge forge gamemode modpack", All(CreateFlow.NeedsJava));
        Assert.Equal("omnihost paper vanilla fabric neoforge forge bedrock", All(CreateFlow.HasWorldSettings));
    }

    static string Apps([System.Runtime.CompilerServices.CallerFilePath] string here = "") => Path.GetFullPath(Path.Combine(Path.GetDirectoryName(here)!, "../../.."));

    /// <summary>Also a guard for later: another place that writes the yes would go round the question.</summary>
    [Fact]
    public void TheYesIsWrittenInOnePlace()
    {
        var files = Directory.EnumerateFiles(Path.Combine(Apps(), "desktop/src"), "*.cs", SearchOption.AllDirectories).Where(f => !f.Contains("/obj/")).ToDictionary(f => Path.GetFileName(f)!, File.ReadAllText, StringComparer.Ordinal);
        Assert.True(files.Count > 50);
        string With(string text) => string.Join(" ", files.Where(f => f.Value.Contains(text)).Select(f => f.Key).Order(StringComparer.Ordinal));
        Assert.Equal("Eula.cs", With("eula=true\\n"));
        Assert.Equal("ConsoleViewModel.cs Modpacks.cs Provisioner.cs", With("Eula.Write("));
    }

    [Fact]
    public void WritingTheYesKeepsOtherLines()
    {
        var file = Path.Combine(_t.Path, "eula.txt");
        Eula.Write(_t.Path);
        Assert.EndsWith("\neula=true\n", File.ReadAllText(file));
        File.WriteAllText(file, "#By changing\n#Date\neula=false\n");
        Eula.Write(_t.Path);
        Assert.Equal("#By changing\n#Date\neula=true\n", File.ReadAllText(file));
    }

    [AvaloniaFact]
    public async Task CreateWaitsForTheTick()
    {
        Allow();
        foreach (var id in new[] { "paper", "gamemode", "modpack" })
        {
            var m = Ready(id, Outside());
            Assert.False(m.EulaAccepted);
            Assert.Equal("Accept the EULA first", m.Missing);
            Assert.False(m.NextCommand.CanExecute(null));
            m.NextCommand.Execute(null); await m.MakeAsync();
            Assert.Equal(Step.Setup, m.Step); Assert.Empty(_orders);
        }
        var yes = Ready("paper", Outside());
        yes.EulaAccepted = true;
        Assert.Null(yes.Missing);
        yes.NextCommand.Execute(null);
        Assert.True(Shot.Until(() => _orders.Count == 1));
        Assert.True(_orders[0].EulaAccepted);
        Assert.False(new CreateWizardViewModel(WizardMode.Custom, Outside()).EulaAccepted);      // the next window starts unticked
        var omni = Ready("omnihost", Outside());
        Assert.False(omni.ShowEula); Assert.Null(omni.Missing);
        omni.NextCommand.Execute(null);
        Assert.True(Shot.Until(() => _orders.Count == 2));
        Assert.False(_orders[1].EulaAccepted);          // nobody was asked, so nobody said yes
    }

    [AvaloniaFact]
    public void TheWelcomeCardWaitsForTheTickToo()
    {
        var made = new List<bool>();
        var home = new MainViewModel().Overview;
        home.QuickMake = (eula, _) => { made.Add(eula); throw new ProvisionException("It broke."); };
        void Press() { home.QuickCreateCommand.Execute(null); Shot.Settle(60); }
        Assert.False(home.QuickEula); Assert.False(home.QuickCreateCommand.CanExecute(null)); Assert.Equal("Accept the EULA first", home.QuickTip);
        home.QuickEula = true;
        Assert.True(home.QuickCreateCommand.CanExecute(null)); Assert.Null(home.QuickTip);
        Press();                                        // the first server asks before downloading, and nobody says yes
        Assert.Equal(CreatePermission.Title, _asked.Asked.Single().Title);
        Assert.True(home.QuickRefused); Assert.Empty(made); Assert.False(AppServices.Settings.CreateAllowed);
        _asked.DownloadReplies.Enqueue(true);
        Press();
        Assert.Equal([true], made); Assert.Equal("It broke.", home.QuickError); Assert.True(home.QuickIdle); Assert.False(home.QuickRefused);
        Press();
        Assert.Equal([true, true], made); Assert.Equal(2, _asked.Asked.Count);       // asked only once
        home.QuickMake = (_, _) => { var r = new ServerRecord { Name = "Mine", Path = _t.Path, ServerType = ServerType.Paper, LaunchTarget = "server.jar" }; AppServices.Store.Add(r); return Task.FromResult(r); };
        Press();
        Assert.False(home.QuickEula);                   // the next one starts unticked
    }

    [AvaloniaFact]
    public void ReadingTheLicenceIsNotAcceptingIt()
    {
        var row = new EulaRow();
        var w = Shot.Host(row, 600, 90, "dark"); w.Show(); Shot.Settle(60);
        var read = row.GetVisualDescendants().OfType<Button>().Single(b => b is not CheckBox);
        var at = read.TranslatePoint(new Point(read.Bounds.Width / 2, read.Bounds.Height / 2), w)!.Value;
        w.MouseDown(at, MouseButton.Left); w.MouseUp(at, MouseButton.Left);
        Assert.Equal([Eula.Url], _asked.OpenedUrls); Assert.False(row.Accepted);
        var box = row.GetVisualDescendants().OfType<CheckBox>().Single();
        box.Focus(NavigationMethod.Tab);
        w.KeyPressQwerty(PhysicalKey.Enter, RawInputModifiers.None);
        Assert.False(row.Accepted);                     // Enter once too often is no yes
        w.KeyPressQwerty(PhysicalKey.Space, RawInputModifiers.None); w.KeyReleaseQwerty(PhysicalKey.Space, RawInputModifiers.None);
        Assert.True(row.Accepted);
        row.Accepted = false; Assert.False(box.IsChecked);
        w.Close();
    }

    // ---- download and run ---------------------------------------------------------------------

    [AvaloniaFact]
    public void DownloadQuestion()
    {
        var m = Ready("paper", Outside());
        m.EulaAccepted = true;
        void Press() { m.NextCommand.Execute(null); Shot.Settle(60); }
        Press();
        Assert.Equal((CreatePermission.Title, CreatePermission.Message(true)), _asked.Asked.Single());
        Assert.True(m.Refused); Assert.Equal(Step.Setup, m.Step); Assert.Empty(_orders); Assert.False(AppServices.Settings.CreateAllowed);
        _asked.DownloadReplies.Enqueue(true);
        Press();                                        // pressing again asks again
        Assert.Single(_orders); Assert.Equal(2, _asked.Asked.Count);
        Assert.True(AppSettings.Load(Path.Combine(_t.Path, "settings.json")).CreateAllowed);     // remembered
        // Whoever has a server already isn't asked, even without that answer.
        AppServices.Settings.CreateAllowed = false;
        Assert.Single(AppServices.Store.All);
        var n = Ready("paper", Outside());
        n.EulaAccepted = true; n.NextCommand.Execute(null);
        Assert.True(Shot.Until(() => _orders.Count == 2)); Assert.Equal(2, _asked.Asked.Count);
    }

    [AvaloniaFact]
    public void MemoryQuestionComesFirst()
    {
        var m = Ready("paper", Outside());
        m.EulaAccepted = true; m.RamMB = 65536;
        _asked.Confirms.Enqueue(false);
        m.NextCommand.Execute(null); Shot.Settle(60);
        Assert.Equal("This PC might struggle with this server", _asked.Asked.Single().Title);
        Assert.Equal(Step.Setup, m.Step); Assert.False(m.Refused); Assert.Empty(_orders); Assert.True(m.NextCommand.CanExecute(null));
        _asked.Asked.Clear(); _asked.Confirms.Enqueue(true); _asked.DownloadReplies.Enqueue(true);
        m.NextCommand.Execute(null);
        Assert.True(Shot.Until(() => _orders.Count == 1));
        Assert.Equal(["This PC might struggle with this server", CreatePermission.Title], _asked.Asked.Select(a => a.Title));
    }

    [AvaloniaFact]
    public void TheQuestionsOpenAboveTheWindowAndStartCareful()
    {
        Assert.Contains("Java", CreatePermission.Message(true)); Assert.DoesNotContain("Java", CreatePermission.Message(false));
        var main = new Window(); main.Show();
        var wizard = new CreateWizardWindow(new CreateWizardViewModel(WizardMode.Custom, Outside())); _ = wizard.ShowDialog(main);
        var answer = new DialogService(main).AskDownloadAsync(java: true); Shot.Settle(60);
        var q = Assert.IsType<QuestionWindow>(Assert.Single(wizard.OwnedWindows));
        Assert.True(q.Buttons[0].IsFocused); Assert.Equal("Don’t allow", q.Buttons[0].Content);
        q.KeyPressQwerty(PhysicalKey.Enter, RawInputModifiers.None);
        Assert.True(Shot.Until(() => answer.IsCompleted)); Assert.False(answer.Result);
        wizard.Close(); main.Close();
    }

    // ---- the way through ------------------------------------------------------------------------

    [AvaloniaFact]
    public void StepsBackAndForth()
    {
        var m = new CreateWizardViewModel(WizardMode.Custom, Outside());
        void Next() => m.NextCommand.Execute(null);
        void Back() => m.BackCommand.Execute(null);
        Assert.Equal("paper", m.Choice); Assert.Equal([Step.Type, Step.Version, Step.Setup], m.Steps);
        Assert.False(m.BackCommand.CanExecute(null)); Back(); Assert.Equal(Step.Type, m.Step);
        Next(); Assert.Equal(Step.Version, m.Step);
        Assert.Equal("26.3", m.Version!.Id);            // the newest stable one
        m.Version = m.Versions.Single(v => v.Id == "1.21"); Next(); Back();
        Assert.Equal("1.21", m.Version.Id);             // going back keeps what was chosen
        Back(); m.Choice = "terraria"; Assert.Equal([Step.Type, Step.Setup], m.Steps);
        Next(); Assert.True(m.Last); Assert.Null(m.Missing); Assert.Equal("My Terraria Server", m.Name); Assert.False(m.HasWorldSettings); Assert.False(m.NeedsJava);
        Assert.Equal(Step.Mode, new CreateWizardViewModel(WizardMode.QuickStart, Outside()).Step);
        Assert.Equal(1, new CreateWizardViewModel(WizardMode.QuickStart, Outside()).Place);
        Assert.Equal(Step.Pack, new CreateWizardViewModel(WizardMode.Modpack, Outside()).Step);
    }

    [AvaloniaFact]
    public void WhatThisComputerCantRunCantBeChosen()
    {
        var mac = new CreateWizardViewModel(WizardMode.Custom, Outside());
        mac.Choice = "bedrock"; mac.Choice = "fivem"; Assert.Equal("paper", mac.Choice);
        Assert.False(mac.Groups[0].Cards.Single(c => c.Id == "bedrock").Can);
        var pc = new CreateWizardViewModel(WizardMode.Custom, Outside(mac: false));
        pc.Choice = "bedrock"; Assert.Equal("bedrock", pc.Choice); Assert.All(pc.Groups.SelectMany(g => g.Cards), c => Assert.True(c.Can));
    }

    [AvaloniaFact]
    public void NameFollowsTheChoiceUntilItIsTyped()
    {
        var m = new CreateWizardViewModel(WizardMode.Custom, Outside()) { Choice = "fabric" };
        Assert.Equal("My Fabric Server", m.Name);
        m.Choice = "gamemode"; m.Mode = CreateFlow.GameModes[1]; Assert.Equal("My Skyblock Server", m.Name); Assert.Equal(RamKind.Minigame, m.RamKind);
        m.Name = "Ours"; m.Choice = "paper"; Assert.Equal("Ours", m.Name);
        m.Name = " "; m.NextCommand.Execute(null); m.NextCommand.Execute(null);
        Assert.Equal("Give it a name", m.Missing);
    }

    [AvaloniaFact]
    public void LateAnswerIsDropped()
    {
        var slow = new TaskCompletionSource<List<VersionInfo>>();
        var m = new CreateWizardViewModel(WizardMode.Custom, Outside(versions: (l, _) => l == Loader.Paper ? slow.Task : Task.FromResult<List<VersionInfo>>([new("fabric", "release")])));
        m.NextCommand.Execute(null);
        Assert.True(m.LoadingVersions); Assert.Equal("Loading versions…", m.Missing);
        m.BackCommand.Execute(null); m.Choice = "fabric"; m.NextCommand.Execute(null);
        Assert.Equal("fabric", m.Version!.Id);
        slow.SetResult([new("paper", "release")]); Shot.Settle(60);
        Assert.Equal("fabric", m.Version.Id); Assert.Equal(["fabric"], m.Versions.Select(v => v.Id));
    }

    [AvaloniaFact]
    public void SearchNeverHidesTheChosenVersion()
    {
        var m = new CreateWizardViewModel(WizardMode.Custom, Outside());
        var w = new CreateWizardWindow(m); w.Show();
        m.NextCommand.Execute(null); Shot.Settle(60);
        var list = w.FindControl<ListBox>("VersionList")!;
        void Is(string? id) { Shot.Settle(30); Assert.Equal(id, m.Version?.Id); Assert.Equal(m.Version, list.SelectedItem); Assert.Equal(id is null ? 0 : 1, m.Versions.Count(v => v.On)); }
        Is("26.3");
        m.VersionQuery = "1.21"; Is("1.21");
        m.VersionQuery = "rc"; Is(null); Assert.Equal("Pick a version", m.Missing); Assert.True(m.NoVersion);
        m.Unstable = true; Is("26.4-rc-2");
        m.VersionQuery = ""; m.Unstable = false; Is("26.3");
        list.SelectedIndex = 1; Is("1.21");
        w.Close();
    }

    [AvaloniaFact]
    public void ErrorsAreShownAndTriedAgain()
    {
        var broken = true;
        var m = new CreateWizardViewModel(WizardMode.Custom, Outside(versions: (_, _) => broken ? throw new HttpRequestException("It broke.") : Task.FromResult<List<VersionInfo>>([new("1", "release")])));
        m.NextCommand.Execute(null);
        Assert.Equal("It broke.", m.VersionsError); Assert.Equal("Pick a version", m.Missing); Assert.False(m.NoVersion);
        broken = false; m.RetryVersionsCommand.Execute(null);
        Assert.Null(m.VersionsError); Assert.Equal("1", m.Version!.Id);
        var p = new CreateWizardViewModel(WizardMode.Modpack, Outside());
        Assert.Equal("Pick a modpack", p.Missing);
        p.Pack = p.Packs[0]; Assert.Null(p.Missing); Assert.Equal("Pack A", p.Name);
        p.PackQuery = "none"; p.SearchPacksCommand.Execute(null);
        Assert.True(p.NoPack); Assert.Equal("Pick a modpack", p.Missing);
    }

    // ---- folders --------------------------------------------------------------------------------

    [AvaloniaFact]
    public async Task AfterAnErrorNothingIsLostAndTheNextTryHasAFreeFolder()
    {
        var m = Ready("paper", Outside(fail: true));
        Assert.False(Directory.Exists(Folder));         // opening the window makes no folder
        m.Name = "Survival"; m.Seed = "42"; m.EulaAccepted = true; m.RamMB = 3072; m.Follow = false;
        await m.MakeAsync();
        Assert.Equal(Step.Setup, m.Step); Assert.Equal("It broke.", m.Error); Assert.True(m.HasError);
        Assert.Equal(("Survival", "42", true, 3072.0, false), (m.Name, m.Seed, m.EulaAccepted, m.RamMB, m.Follow));
        Assert.Equal("Survival-2", Path.GetFileName(m.Dir));
        await m.MakeAsync();
        Assert.Equal(["Survival", "Survival-2"], _orders.Select(o => Path.GetFileName(o.Dir)));
        Assert.Equal("half", File.ReadAllText(Path.Combine(Folder, "Survival", "server.jar")));     // the first folder is left alone
        Assert.Empty(AppServices.Store.All);
    }

    [AvaloniaFact]
    public async Task TheFinishedServerIsInTheListAndClosingStopsTheWork()
    {
        Allow();
        var m = Ready("paper", Outside()); var closed = false;
        m.RequestClose += () => closed = true; m.EulaAccepted = true; m.Motd = "Hi"; m.MaxPlayers = 7;
        await m.MakeAsync();
        Assert.True(closed); Assert.Equal(m.CreatedId, Assert.Single(AppServices.Store.All).Id);
        Assert.Equal(("Hi", 7, "26.3"), (_orders[0].World.Motd, _orders[0].World.MaxPlayers, _orders[0].Version));
        var stopped = false;
        var slow = new CreateWizardViewModel.Outside { Versions = Outside().Versions, Memory = Outside().Memory, Folder = Folder, Make = async (_, _, ct) => { try { await Task.Delay(-1, ct); } catch (OperationCanceledException) { stopped = true; throw; } throw new InvalidOperationException(); } };
        var n = Ready("paper", slow); n.EulaAccepted = true;
        var w = new CreateWizardWindow(n); w.Show();
        var job = n.MakeAsync(); Shot.Settle(60);
        Assert.True(n.IsWorking); w.KeyPressQwerty(PhysicalKey.Escape, RawInputModifiers.None); Assert.True(w.IsVisible);       // Esc doesn't throw the work away
        w.Close(); await job;
        Assert.True(stopped); Assert.Null(n.CreatedId); Assert.Single(AppServices.Store.All);
    }

    [Theory]
    [InlineData("My Server", "", "My-Server")] [InlineData("  a & b/../c  ", "", "a-b-c")] [InlineData("../..", "", "server")] [InlineData("Žuti_1", "", "Žuti_1")] [InlineData("a", "a,a-2", "a-3")]
    public void FolderNames(string name, string taken, string folder) =>
        Assert.Equal(folder, Path.GetFileName(CreateFlow.Folder(name, Path.GetTempPath(), d => taken.Split(',').Contains(Path.GetFileName(d)))));

    // ---- what was asked reaches the server ----------------------------------------------------------

    /// <summary>The same table as <c>testTheOrderBecomesTheRightDownload</c> in the Mac app.</summary>
    [Theory]
    [InlineData("paper", "1.21.11", "1.21.11", null)] [InlineData("vanilla", "26.4", "26.4", null)] [InlineData("fabric", "1.20.4", "1.20.4", null)]
    [InlineData("neoforge", "21.1.172", "1.21.1", "21.1.172")] [InlineData("forge", "1.20.1-47.4.0", "1.20.1", "1.20.1-47.4.0")]
    public void TheOrderBecomesTheRightDownload(string choice, string version, string minecraft, string? build)
    {
        var spec = ServerMaker.Spec(new CreateOrder(choice, version, CreateFlow.GameModes[0], null, "Ours", "/d", 3072, "/j/java", new(), new HashSet<int>(), true));
        Assert.Equal(new CreateSpec(Enum.Parse<Loader>(choice, true), minecraft, build, "/d", "Ours", 3072, "/j/java"), spec);
    }

    [Fact]
    public void FirstSettingsReachTheServer()
    {
        Properties Made(string choice)
        {
            File.WriteAllText(Path.Combine(_t.Path, "server.properties"), "server-port=25565\nmotd=x\ngamemode=survival\ndifficulty=easy\nmax-players=20\nlevel-seed=\n");
            ServerMaker.FirstSettings(new CreateOrder(choice, "1.21", CreateFlow.GameModes[0], null, "Ours", _t.Path, 3072, "java", new("42", "creative", "hard", "Hi", 7), new HashSet<int> { 25565, 19132 }, true));
            var p = Properties.Load(_t.Path);
            Assert.Equal(("42", "creative", "hard", "7"), (p.GetOr("level-seed", ""), p.GetOr("gamemode", ""), p.GetOr("difficulty", ""), p.GetOr("max-players", "")));
            Assert.DoesNotContain(p.GetInt("server-port", 25565), new[] { 25565, 19132 });          // those are taken
            return p;
        }
        var java = Made("paper");
        Assert.Equal("Hi", java.GetOr("motd", "")); Assert.Equal(java.GetInt("server-port", 0) + 10, java.GetInt("rcon.port", 0));
        Assert.Equal("Hi", Made("bedrock").GetOr("server-name", ""));
    }

    /// <summary>Closing the window while a server is made must not leave Java running behind it.</summary>
    [Fact]
    public async Task ClosingEndsTheProgramThatWasRunning()
    {
        if (OperatingSystem.IsWindows()) return;        // the made-up Java is a shell script
        var java = Path.Combine(_t.Path, "java"); var note = Path.Combine(_t.Path, "pid");
        File.WriteAllText(java, "#!/bin/sh\necho $$ > pid.new; mv pid.new pid\nexec sleep 60\n");
        File.SetUnixFileMode(java, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        async Task Ends(Func<CancellationToken, Task> work)
        {
            File.Delete(note);
            using var closed = new CancellationTokenSource();
            var job = work(closed.Token);
            for (var i = 0; i < 200 && !File.Exists(note); i++) await Task.Delay(20);
            var pid = int.Parse(File.ReadAllText(note));
            Assert.False(System.Diagnostics.Process.GetProcessById(pid).HasExited);
            closed.Cancel();
            try { await job; } catch (OperationCanceledException) { }
            bool Runs() { try { return !System.Diagnostics.Process.GetProcessById(pid).HasExited; } catch (ArgumentException) { return false; } }
            for (var i = 0; i < 100 && Runs(); i++) await Task.Delay(20);
            Assert.False(Runs());
        }
        await Ends(ct => Proc.RunAsync(java, ["-jar", "installer.jar"], _t.Path, TimeSpan.FromMinutes(1), ct));
        await Ends(ct => Provisioner.FirstBootAsync(new CreateSpec(Loader.Paper, "1.21", null, _t.Path, "x", 1024, java), _t.Path, java, "server.jar", ServerType.Paper, null, ct));
    }

    // ---- lists, corners, sizes --------------------------------------------------------------------

    [Fact]
    public void NewestFirst()
    {
        string Ids(params string[] v) => string.Join(" ", Provisioner.NewestFirst(v.Select(id => new VersionInfo(id, "release"))).Select(x => x.Id));
        Assert.Equal("26.4.1 26.4 26.4-rc-2 26.4-rc-1 1.21.11 1.21.11-pre5 1.21 1.10 1.9", Ids("1.9", "26.4-rc-1", "1.21.11", "26.4", "26.4.1", "1.10", "26.4-rc-2", "1.21.11-pre5", "1.21"));
        var forge = Provisioner.NewestFirst([new("1.20.1-47.4.0", "beta"), new("1.20.1-47.2.0", "release"), new("1.8.9-11.15.1", "release"), new("1.8.9-11.15.1", "beta"), new("1.7.2-10.1", "beta"), new("1.7.2-10.1", "release")]);
        Assert.Equal("1.20.1-47.4.0 1.20.1-47.2.0 1.8.9-11.15.1 1.7.2-10.1", string.Join(" ", forge.Select(v => v.Id)));
        Assert.Equal("beta release release release", string.Join(" ", forge.Select(v => v.Kind)));
    }

    /// <summary>The same table as <c>testCornersBesideAChosenCard</c> in the Mac app: top left, top right, bottom right, bottom left.</summary>
    [Theory]
    [InlineData("1,2,2", -1, "24,24,6,6 6,6,6,6 6,6,6,6 6,6,6,24 6,6,24,6")]
    [InlineData("1,2,2", 1, "24,24,6,14 24,24,24,24 14,6,6,14 14,14,6,24 6,6,24,6")]
    [InlineData("1,2,2", 0, "24,24,24,24 14,14,6,6 14,14,6,6 6,6,6,24 6,6,24,6")]
    [InlineData("2", 1, "24,14,14,24 24,24,24,24")]
    public void CornersBesideAChosenCard(string rows, int chosen, string corners) =>
        Assert.Equal(corners, string.Join(" ", Block.Corners([.. rows.Split(',').Select(int.Parse)], chosen).Select(c => $"{c.TopLeft},{c.TopRight},{c.BottomRight},{c.BottomLeft}")));

    [Fact]
    public void WindowFitsTheScreen()
    {
        Assert.Equal(720, CreateWizardWindow.HeightFor(1080)); Assert.Equal(620, CreateWizardWindow.HeightFor(700)); Assert.Equal(520, CreateWizardWindow.HeightFor(400));
    }

    // ---- keys and clicks, in a real window --------------------------------------------------------

    static void Press(Window w, PhysicalKey key) { w.KeyPressQwerty(key, RawInputModifiers.None); if (w.IsVisible) w.KeyReleaseQwerty(key, RawInputModifiers.None); Shot.Settle(60); }
    static void Click(Window w, Control c, int times = 1)
    {
        var at = c.TranslatePoint(new Point(c.Bounds.Width / 2, 20), w)!.Value;
        for (var i = 0; i < times; i++) { w.MouseDown(at, MouseButton.Left); w.MouseUp(at, MouseButton.Left); Shot.Settle(60); }      // nobody clicks twice within one frame
    }
    static List<ChoiceCard> Cards(Window w) => [.. w.GetVisualDescendants().OfType<ChoiceCard>().Where(c => c.IsEffectivelyVisible)];

    [AvaloniaFact]
    public void EnterGoesOnButNeverPastTheEula()
    {
        Allow();
        var m = new CreateWizardViewModel(WizardMode.Custom, Outside()); var w = new CreateWizardWindow(m); w.Show(); Shot.Settle(60);
        Cards(w)[3].Focus(NavigationMethod.Tab);
        Press(w, PhysicalKey.Enter); Assert.Equal(Step.Version, m.Step); Assert.Equal("paper", m.Choice);        // Enter is Next, also on a card
        w.FindControl<ListBox>("VersionList")!.ContainerFromIndex(0)!.Focus(NavigationMethod.Tab);
        Press(w, PhysicalKey.Enter); Assert.Equal(Step.Setup, m.Step);
        Press(w, PhysicalKey.Enter); Assert.Equal(Step.Setup, m.Step); Assert.Empty(_orders); Assert.Empty(_asked.Asked); Assert.False(m.EulaAccepted);
        m.EulaAccepted = true; m.RamMB = 4096;
        Press(w, PhysicalKey.Enter); Assert.True(Shot.Until(() => _orders.Count == 1));
    }

    [AvaloniaFact]
    public void EnterInTheModpackSearchDoesNotGoOn()
    {
        var m = new CreateWizardViewModel(WizardMode.Modpack, Outside()); var w = new CreateWizardWindow(m); w.Show(); Shot.Settle(60);
        m.Pack = m.Packs[0]; Assert.Null(m.Missing);
        Press(w, PhysicalKey.Enter); Assert.Equal(Step.Pack, m.Step);
        m.PackQuery = "none"; w.FindControl<SearchBox>("PackSearch")!.Focus();
        Press(w, PhysicalKey.Enter); Assert.Equal(Step.Pack, m.Step); Assert.True(m.NoPack);
        w.Close();
    }

    [AvaloniaFact]
    public void OneClickChoosesAndADoubleClickGoesOn()
    {
        var m = new CreateWizardViewModel(WizardMode.Custom, Outside()); var w = new CreateWizardWindow(m); w.Show(); Shot.Settle(400);
        var fabric = Cards(w).Single(c => c.DataContext is PickCard { Id: "fabric" });
        Click(w, fabric); Assert.Equal("fabric", m.Choice); Assert.Equal(Step.Type, m.Step); Assert.True(fabric.On); Assert.Equal(new CornerRadius(24), fabric.CornerRadius);
        Assert.Equal(1, fabric.GetVisualAncestors().OfType<ScrollViewer>().First().Opacity);      // the step doesn't fade in again
        Assert.Single(Cards(w), c => c.On);
        fabric.Focus(NavigationMethod.Tab);
        var vanilla = Cards(w).Single(c => c.DataContext is PickCard { Id: "vanilla" });
        vanilla.Focus(NavigationMethod.Tab); Press(w, PhysicalKey.Space); Assert.Equal("vanilla", m.Choice);
        Shot.Settle(700);
        Click(w, fabric, 2); Assert.Equal("fabric", m.Choice); Assert.Equal(Step.Version, m.Step);
        Shot.Settle(400);
        Click(w, w.FindControl<ListBox>("VersionList")!.ContainerFromIndex(1)!, 2); Assert.Equal(Step.Setup, m.Step); Assert.Equal("1.21", m.Version!.Id);
        // Bedrock can't run on a Mac: neither a click nor a key gets it.
        m.BackCommand.Execute(null); m.BackCommand.Execute(null); Shot.Settle(700);
        var bedrock = Cards(w).Single(c => c.DataContext is PickCard { Id: "bedrock" });
        bedrock.BringIntoView(); Shot.Settle(60); Click(w, bedrock); Assert.Equal("fabric", m.Choice); Assert.False(bedrock.Focusable);
        w.Close();
    }

    [AvaloniaFact]
    public void AButtonInTheWizardStillLiftsUnderThePointer()
    {
        var m = new CreateWizardViewModel(WizardMode.Custom, Outside()); var w = new CreateWizardWindow(m); w.Show(); Movement.Apply(w); Shot.Settle(400);
        Click(w, Cards(w).Single(c => c.DataContext is PickCard { Id: "fabric" })); Shot.Settle(500);
        // a button inside a step: the setup page has its own (steps fade in with a movement of their own)
        m.NextCommand.Execute(null); Shot.Settle(500);
        m.NextCommand.Execute(null); Shot.Settle(800);
        var buttons = w.GetVisualDescendants().OfType<Button>()
            .Where(b => b.IsEffectivelyVisible && b.IsEffectivelyEnabled && b is not ChoiceCard && b.Bounds.Width > 0 && b.GetType() == typeof(Button)
                // the step bar's own two stay put under the pointer, by design (Controls.axaml, Button.back and Button.next)
                && !b.Classes.Contains("back") && !b.Classes.Contains("next")).ToList();
        Assert.NotEmpty(buttons);
        var lifted = TransformOperations.Parse("translateY(-1px)").Value;
        foreach (var b in buttons)
        {
            b.BringIntoView(); Shot.Settle(30);
            w.MouseMove(b.TranslatePoint(new Point(b.Bounds.Width / 2, b.Bounds.Height / 2), w)!.Value); Shot.Settle(600);
            Assert.True(b.IsPointerOver);
            Assert.True(lifted == b.RenderTransform?.Value, $"{b.Name} [{string.Join(' ', b.Classes)}] '{b.Content}' is not lifted");
        }
        w.Close();
    }

    [AvaloniaFact]
    public void EscClosesTheWindowButClearsASearchFirst()
    {
        var m = new CreateWizardViewModel(WizardMode.Custom, Outside()); var w = new CreateWizardWindow(m); w.Show();
        m.NextCommand.Execute(null); Shot.Settle(60);
        w.GetVisualDescendants().OfType<SearchBox>().First(s => s.IsEffectivelyVisible).Focus(); m.VersionQuery = "1";
        Press(w, PhysicalKey.Escape); Assert.Equal("", m.VersionQuery); Assert.True(w.IsVisible);
        Press(w, PhysicalKey.Escape); Assert.False(w.IsVisible);
    }

    // ---- the same in both apps ----------------------------------------------------------------------

    /// <summary>The Mac app has its own copy of the choices, words and rules, so they are read from there and compared.</summary>
    [Fact]
    public void ChoicesAndWordsAreTheSameAsOnTheMac()
    {
        var core = Path.Combine(Apps(), "mac/craftpanel-Swift/craftpanel-Swift/Core");
        var swift = File.ReadAllText(Path.Combine(core, "CreateFlow.swift")).Replace("\\(PumpkinEngine.minecraftVersion)", Core.Adapters.PumpkinEngine.MinecraftVersion);
        // The engine list is one line per Minecraft version, and the same in both apps.
        var engines = Regex.Matches(File.ReadAllText(Path.Combine(core, "PumpkinEngine.swift")), @"Release\(tag: ""(.+?)"", worldVersions: (\d+)\.\.\.(\d+), oldestWorld: ""(.+?)""\)");
        Assert.Equal(engines.Select(m => new Core.Adapters.PumpkinEngine.Release(m.Groups[1].Value, int.Parse(m.Groups[2].Value), int.Parse(m.Groups[3].Value), m.Groups[4].Value)), Core.Adapters.PumpkinEngine.Releases);
        string? Get(string line, string name) => Regex.Match(line, $@"\b{name}: ""((?:[^""\\]|\\.)*)""") is { Success: true } m ? m.Groups[1].Value : null;
        bool Has(string line, string name) => line.Contains($", {name}: true");
        var choices = swift.Split('\n').Where(l => l.TrimStart().StartsWith("Choice(id:")).Select(l => new CreateFlow.Choice(Get(l, "id")!, Get(l, "name")!, Get(l, "icon")!, Get(l, "blurb")!, Get(l, "tag"),
            int.Parse(Regex.Match(l + " speed: 0", @"speed: (\d)").Groups[1].Value), Has(l, "plugins"), Has(l, "mods")));
        Assert.Equal(choices, CreateFlow.Groups.SelectMany(g => g.Choices));
        var modes = swift.Split('\n').Where(l => l.TrimStart().StartsWith("GameMode(id:")).Select(l => new CreateFlow.GameMode(Get(l, "id")!, Get(l, "name")!, Get(l, "icon")!, Get(l, "blurb")!, Get(l, "plugin"), Get(l, "pluginName"), Has(l, "minigame")));
        Assert.Equal(modes, CreateFlow.GameModes);
        foreach (var (title, _, rows) in CreateFlow.Groups) Assert.Contains($"(\"{title}\", ", swift);
        Assert.Contains("minecraft, [1, 2, 2, 2]", swift); Assert.Equal([1, 2, 2, 2], CreateFlow.Groups[0].Rows);

        var words = Enum.GetValues<Step>().Select(CreateFlow.Hint)
            .Concat([CreateFlow.EulaText, CreateFlow.EulaHint, CreatePermission.Title, CreatePermission.Refused, CreateFlow.Cannot("bedrock", true)!, CreateFlow.Cannot("fivem", true)!])
            .Concat(new[] { Step.Type, Step.Mode, Step.Pack }.Select(s => CreateFlow.Title(s, "paper", CreateFlow.GameModes[0], "")))
            .Concat(new[] { (Step.Version, false), (Step.Version, true), (Step.Pack, false), (Step.Pack, true) }.Select(x => CreateFlow.Missing(x.Item1, false, x.Item2, "", false, "paper")!))
            .Concat([CreateFlow.Missing(Step.Setup, true, false, "", true, "paper")!, CreateFlow.Missing(Step.Setup, true, false, "x", false, "paper")!]);
        Assert.All(words, w => Assert.Contains($"\"{w}\"", swift));
        foreach (var java in new[] { true, false }) Assert.Contains(CreatePermission.Message(java)[..^"Friends on your network can join while it is on. You are asked only once.".Length], swift);
        Assert.Contains(Eula.Url, File.ReadAllText(Path.Combine(core, "Eula.swift")));
    }
}
