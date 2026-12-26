using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Input;
using Avalonia.VisualTree;
using CraftPanel.App.Controls;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core;
using CraftPanel.Core.Adapters;
using Xunit;

namespace CraftPanel.Tests;

/// <summary>"Add a server", "Change version or loader" and "Move to OMNIHost": what they say, when the verb works, and what
/// a press does. Nobody on the internet is asked and no engine is downloaded: the core calls are replaced.</summary>
public class WindowTests
{
    /// <summary>Puts every replaced call back when a test is done.</summary>
    sealed class Fakes : IDisposable
    {
        readonly Func<string, Task<DetectionResult>> _detect = AddServerViewModel.Detect;
        readonly Func<Loader, Task<List<VersionInfo>>> _list = ChangeVersionViewModel.ListVersions;
        readonly Func<string, Task> _backup = ChangeVersionViewModel.BackUpFirst;
        readonly Func<ServerRecord, Loader, string, IProgress<ProvisionProgress>, Task<(Created Created, string Java)>> _swap = ChangeVersionViewModel.Swap;
        readonly Func<IProgress<ProvisionProgress>, Task<string>> _engine = MoveToOmniHostViewModel.EnsureEngine;
        readonly Func<OmniHostTransfer.Plan, string, IProgress<string>, Task> _perform = MoveToOmniHostViewModel.Perform;

        public Fakes()
        {
            // a call a test didn't think of fails loudly instead of reaching out
            ChangeVersionViewModel.BackUpFirst = _ => throw new InvalidOperationException("no backup expected");
            ChangeVersionViewModel.Swap = (_, _, _, _) => throw new InvalidOperationException("no swap expected");
            MoveToOmniHostViewModel.EnsureEngine = _ => throw new InvalidOperationException("no engine expected");
            MoveToOmniHostViewModel.Perform = (_, _, _) => throw new InvalidOperationException("no copy expected");
        }

        public void Dispose()
        {
            AddServerViewModel.Detect = _detect; ChangeVersionViewModel.ListVersions = _list; ChangeVersionViewModel.BackUpFirst = _backup;
            ChangeVersionViewModel.Swap = _swap; MoveToOmniHostViewModel.EnsureEngine = _engine; MoveToOmniHostViewModel.Perform = _perform;
        }
    }

    static DetectionResult Found(string dir, ServerType type = ServerType.Paper, string target = "paper.jar") =>
        new(dir, true, type, target, "1.21.1", ["paper.jar is in the folder"], new CraftPanel.Core.Java.JavaInfo("/opt/java21/bin/java", "21", 21, true), ["No EULA yet."]);
    static DetectionResult Nothing(string dir, params string[] warnings) => new(dir, false, null, null, null, [], null, warnings);

    static T Part<T>(Window w, string name) where T : Control => w.GetVisualDescendants().OfType<T>().First(c => c.Name == name);
    static List<string> Words(Window w) => [.. w.GetVisualDescendants().OfType<TextBlock>().Where(t => t.IsEffectivelyVisible).Select(t => t.Text ?? "")];

    static void Click(Window w, Control c)
    {
        Shot.Until(() => c.IsEffectivelyVisible && c.Bounds.Width > 0, 2000);
        c.BringIntoView(); Shot.Settle(30);
        var at = c.TranslatePoint(new Point(c.Bounds.Width / 2, c.Bounds.Height / 2), w)!.Value;
        w.MouseDown(at, MouseButton.Left); w.MouseUp(at, MouseButton.Left);
        Shot.Settle(60);
    }

    /// <summary>A window opens at its own height; nothing may reach past its sides, and all of it must fit on a small screen.</summary>
    static void Fits(Window w, string name)
    {
        Shot.Settle(200);
        Assert.Equal(520, w.ClientSize.Width);
        Assert.InRange(w.ClientSize.Height, 150, 680);
        LayoutRules.NothingSticksOut(w, name);
        var cancel = Part<Button>(w, "PART_Cancel");
        var verb = Part<Button>(w, "PART_Verb");
        if (verb.IsVisible) { Assert.Equal(cancel.Bounds.Width, verb.Bounds.Width, 1.0); Assert.InRange(verb.Bounds.Width, 220, 240); }
        else Assert.InRange(cancel.Bounds.Width, 460, 480);                  // on its own it fills the row
        Assert.True(cancel.TranslatePoint(new Point(0, cancel.Bounds.Height), w)!.Value.Y <= w.ClientSize.Height, name + ": the buttons are cut off");
    }

    static void Picture(Window w, string name)
    {
        foreach (var theme in new[] { "dark", "light" })
        {
            Palette.Make(theme).Apply(Application.Current!);
            Shot.Save(w, $"window-{name}-{theme}");
        }
        Palette.Make("dark").Apply(Application.Current!);
    }

    // ---- add a server -------------------------------------------------------------------------

    [AvaloniaFact]
    public void TheWordsAreTheMacs()
    {
        Assert.Equal(("Add a server", "From a folder you already have.", "Add server"), (AddServerViewModel.Title, AddServerViewModel.Line, AddServerViewModel.Verb));
        Assert.Equal("Change version or loader", ChangeVersionViewModel.Title);
        Assert.Equal("Only the server jar is replaced. Your world, mods, plugins and settings stay. A backup is taken first.", ChangeVersionViewModel.Line);
        Assert.Equal("Change version", ChangeVersionViewModel.Verb);
        Assert.Equal("Move to OMNIHost", MoveToOmniHostViewModel.Title);
        Assert.Equal("Move to OMNIHost", MoveToOmniHostViewModel.Verb);
        Assert.Equal("“Sky” is copied into a new OMNIHost server. This one is not changed.", MoveToOmniHostViewModel.LineFor("Sky"));

        // and against the Mac's own file, when it is there
        var mac = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "../../../../../../mac/craftpanel-Swift/craftpanel-Swift/Views/CPWindow.swift"));
        if (!File.Exists(mac)) return;
        var swift = File.ReadAllText(mac);
        foreach (var words in new[] { AddServerViewModel.Title, AddServerViewModel.Line, AddServerViewModel.Verb, ChangeVersionViewModel.Title, ChangeVersionViewModel.Line, ChangeVersionViewModel.Verb, MoveToOmniHostViewModel.Title })
            Assert.Contains($"\"{words}\"", swift);
    }

    [AvaloniaFact]
    public async Task AddShowsWhatWasFoundAndAddsOnPressWithTheTypedName()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        var folder = Path.Combine(t.Path, "Old Survival"); Directory.CreateDirectory(folder);
        var look = new TaskCompletionSource<DetectionResult>();
        AddServerViewModel.Detect = _ => look.Task;
        var vm = new AddServerViewModel(folder);
        var w = new AddServerWindow(vm); w.Show(); Shot.Settle(150);

        Assert.True(vm.Scanning); Assert.Equal("Looking in Old Survival…", vm.ScanningText);
        Assert.Contains("Looking in Old Survival…", Words(w));
        Assert.False(vm.AddCommand.CanExecute(null));
        Fits(w, "add-looking"); Picture(w, "add-looking");

        look.SetResult(Found(folder)); await vm.Loaded; Shot.Settle(200);
        Assert.True(vm.Found); Assert.Equal("Add server", vm.VerbNow);
        foreach (var words in new[] { "Add a server", "From a folder you already have.", "Detected", "Type", "Paper", "Minecraft version", "1.21.1", "Launch target", "paper.jar",
            "Why we think this", "paper.jar is in the folder", "Setup", "Name", "Java path", "Memory" })
            Assert.Contains(words, Words(w));
        Assert.Equal("/opt/java21/bin/java", vm.JavaPath);
        Assert.Equal("Old Survival", vm.Name);
        Fits(w, "add-found"); Picture(w, "add-found");

        vm.Name = "  The old one  "; vm.Ram = 6144;
        Assert.Equal("6 GB", vm.RamText);
        var before = AppServices.Store.All.Count;
        Click(w, Part<Button>(w, "PART_Verb"));
        Assert.Equal(before + 1, AppServices.Store.All.Count);
        var rec = AppServices.Store.All.Single(r => r.Id == vm.Added!.Id);
        Assert.Equal(("The old one", folder, ServerType.Paper, "paper.jar", "1.21.1", "/opt/java21/bin/java", 6144u), (rec.Name, rec.Path, rec.ServerType, rec.LaunchTarget, rec.McVersion, rec.JavaPath, rec.RamMB));
        Assert.Empty(vm.Added!.Notes);
        Assert.True(Shot.Until(() => !w.IsVisible));
    }

    [AvaloniaFact]
    public async Task AddWithNothingThereOffersOnlyClose()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        AddServerViewModel.Detect = dir => Task.FromResult(Nothing(dir));
        var vm = new AddServerViewModel(t.Path);
        await vm.Loaded;
        var w = new AddServerWindow(vm); w.Show(); Shot.Settle(200);
        Assert.Null(vm.VerbNow);
        Assert.Contains("Nothing detected", Words(w));
        Assert.Contains("This doesn't look like a Minecraft server folder.", Words(w));
        Assert.False(Part<Button>(w, "PART_Verb").IsVisible);
        Assert.Equal("Close", Part<Button>(w, "PART_Cancel").Content);
        Fits(w, "add-nothing"); Picture(w, "add-nothing");
        var before = AppServices.Store.All.Count;
        Click(w, Part<Button>(w, "PART_Cancel"));
        Assert.False(w.IsVisible); Assert.Null(vm.Added); Assert.Equal(before, AppServices.Store.All.Count);
    }

    [AvaloniaFact]
    public async Task AddSaysTheDetectorsOwnWarningWhenItHasOne()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        AddServerViewModel.Detect = dir => Task.FromResult(Nothing(dir, "Only a world is in here."));
        var vm = new AddServerViewModel(t.Path);
        await vm.Loaded;
        Assert.Equal("Only a world is in here.", vm.NothingText);
    }

    [AvaloniaFact]
    public async Task AGameServerAsksForNoJavaAndKeepsItsNotes()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        var folder = Path.Combine(t.Path, "terraria"); Directory.CreateDirectory(folder);
        AddServerViewModel.Detect = dir => Task.FromResult(new DetectionResult(dir, true, ServerType.Terraria, "TerrariaServer.exe", null, [], null, []));
        var vm = new AddServerViewModel(folder);
        await vm.Loaded;
        var w = new AddServerWindow(vm); w.Show(); Shot.Settle(150);
        Assert.False(vm.UsesJava);
        Assert.DoesNotContain("Java path", Words(w));
        Assert.DoesNotContain("Memory", Words(w));
        Assert.DoesNotContain("Minecraft version", Words(w));
        vm.AddCommand.Execute(null);
        var rec = AppServices.Store.All.Single(r => r.Id == vm.Added!.Id);
        Assert.Equal("", rec.JavaPath);
        Assert.NotEmpty(vm.Added!.Notes);
        w.Close();
    }

    [AvaloniaFact]
    public async Task EscClosesAddWithoutAdding()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        AddServerViewModel.Detect = dir => Task.FromResult(Found(dir));
        var vm = new AddServerViewModel(t.Path);
        await vm.Loaded;
        var w = new AddServerWindow(vm); w.Show(); Shot.Settle(150);
        var before = AppServices.Store.All.Count;
        w.KeyPressQwerty(PhysicalKey.Escape, RawInputModifiers.None); Shot.Settle(100);
        Assert.False(w.IsVisible); Assert.Null(vm.Added); Assert.Equal(before, AppServices.Store.All.Count);
    }

    [AvaloniaFact]
    public async Task PickingOrDroppingAFolderGoesThroughTheWindowAndOpensWhatWasAdded()
    {
        using var t = Shot.Seed();
        var dialogs = new FakeDialogs(); Dialogs.Current = dialogs;
        var main = new MainViewModel();
        await main.AddFolderAsync("/some/folder");
        Assert.Equal(["/some/folder"], dialogs.AddAsked);
        Assert.Null(main.Selected);                                        // closed: nothing opens

        var rec = AppServices.Store.All[1];
        dialogs.AddResult = new AddedServer(rec.Id, "Terraria", ["one", "two"]);
        await main.AddFolderAsync("/other");
        Assert.Equal(rec.Id, main.Selected?.Id);
        Assert.Contains(("Set up Terraria", "one\n\ntwo"), dialogs.Asked);
    }

    // ---- change version -----------------------------------------------------------------------

    static void Versions(params string[] releases) =>
        ChangeVersionViewModel.ListVersions = _ => Task.FromResult<List<VersionInfo>>([.. releases.Select(v => new VersionInfo(v, "release")), new VersionInfo("26w01a", "snapshot")]);

    static ServerRecord Paper() => AppServices.Store.All[1];        // Survival SMP, Paper 1.21.1

    [AvaloniaFact]
    public void ChangeVersionStartsOnWhatTheServerIsAndWarnsAboutGoingBack()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        Versions("1.21.4", "1.21.1", "1.20.4");
        var vm = new ChangeVersionViewModel(Paper());
        var w = new ChangeVersionWindow(vm); w.Show(); Shot.Settle(250);

        Assert.Equal(Loader.Paper, vm.SelectedLoader.Loader);
        Assert.Equal("1.21.1", vm.Selected?.Id);
        Assert.False(vm.HasWarning);
        Assert.Equal(["1.21.4", "1.21.1", "1.20.4"], vm.Versions.Select(v => v.Id));
        vm.ShowUnstable = true;
        Assert.Contains(vm.Versions, v => v.Id == "26w01a");
        Assert.Equal("1.21.1", vm.Selected?.Id);                        // what was chosen stays chosen
        vm.ShowUnstable = false;
        Fits(w, "change"); Picture(w, "change");

        vm.Selected = vm.Versions.Single(v => v.Id == "1.20.4"); Shot.Settle(150);
        Assert.Equal("Going back from 1.21.1 to 1.20.4 can corrupt a world that was already opened in the newer version. Keep the backup.", vm.Warning);
        Assert.Contains(vm.Warning, Words(w));
        Fits(w, "change-back"); Picture(w, "change-back");

        vm.Query = "zzz"; Shot.Settle(150);
        Assert.True(vm.NoVersions); Assert.Null(vm.Selected); Assert.False(vm.ApplyCommand.CanExecute(null));
        Assert.Contains("No versions match", Words(w));
        w.Close();
    }

    [AvaloniaTheory]
    [InlineData("1.20.4", "1.21", true)] [InlineData("1.21", "1.21.1", true)] [InlineData("1.21.1", "1.21.1", false)] [InlineData("26.1", "1.21.8", false)]
    public void OlderComparesTheNumbers(string a, string b, bool older) => Assert.Equal(older, ChangeVersionViewModel.Older(a, b));

    [AvaloniaFact]
    public void ChangeVersionBacksUpBeforeItReplacesAnything()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        var dialogs = new FakeDialogs(); Dialogs.Current = dialogs;
        Versions("1.21.4", "1.21.1");
        var order = new List<string>();
        var rec = Paper();
        ChangeVersionViewModel.BackUpFirst = dir => { order.Add("backup " + Path.GetFileName(dir)); return Task.CompletedTask; };
        ChangeVersionViewModel.Swap = (r, loader, v, _) => { order.Add($"swap {loader} {v}"); return Task.FromResult((new Created(ServerType.Fabric, "fabric.jar", v, r.Path, "j21"), "j21")); };
        var vm = new ChangeVersionViewModel(rec);
        var w = new ChangeVersionWindow(vm); w.Show(); Shot.Settle(200);
        Click(w, w.GetVisualDescendants().OfType<RadioButton>().Single(r => r.Content as string == "Fabric"));
        Assert.Equal(Loader.Fabric, vm.SelectedLoader.Loader);
        vm.Selected = vm.Versions.Single(v => v.Id == "1.21.4");
        Click(w, Part<Button>(w, "PART_Verb"));

        Assert.Equal(["backup Survival SMP", "swap Fabric 1.21.4"], order);
        var now = AppServices.Store.All.Single(r => r.Id == rec.Id);
        Assert.Equal((ServerType.Fabric, "fabric.jar", "1.21.4", "j21"), (now.ServerType, now.LaunchTarget, now.McVersion, now.JavaPath));
        Assert.Empty(dialogs.Asked);                                     // the window is the question
        Assert.True(Shot.Until(() => !w.IsVisible));
    }

    [AvaloniaFact]
    public void AFailedBackupStopsEverythingAndKeepsWhatWasChosen()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        Versions("1.21.4", "1.21.1");
        ChangeVersionViewModel.BackUpFirst = _ => Task.FromException(new ProvisionException("The safety backup failed verification — stopping before touching anything."));
        var vm = new ChangeVersionViewModel(Paper());                    // Swap would throw "no swap expected"
        var w = new ChangeVersionWindow(vm); w.Show(); Shot.Settle(200);
        vm.Selected = vm.Versions.Single(v => v.Id == "1.21.4"); vm.Query = "1.21";
        Click(w, Part<Button>(w, "PART_Verb"));

        Assert.True(w.IsVisible); Assert.False(vm.Busy);
        Assert.Equal("The safety backup failed verification — stopping before touching anything.", vm.Error);
        Assert.Equal(("1.21.4", "1.21"), (vm.Selected?.Id, vm.Query));
        Assert.Equal("1.21.1", Paper().McVersion);
        Assert.Contains(vm.Error, Words(w));
        Fits(w, "change-failed"); Picture(w, "change-failed");
        w.Close();
    }

    [AvaloniaFact]
    public void WhileItChangesTheVerbTurnsAndNothingClosesTheWindow()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        Versions("1.21.4", "1.21.1");
        var backup = new TaskCompletionSource();
        ChangeVersionViewModel.BackUpFirst = _ => backup.Task;
        ChangeVersionViewModel.Swap = (r, _, v, _) => Task.FromResult((new Created(r.ServerType, r.LaunchTarget, v, r.Path, "j"), "j"));
        var vm = new ChangeVersionViewModel(Paper());
        var w = new ChangeVersionWindow(vm); w.Show(); Shot.Settle(200);
        vm.Selected = vm.Versions.Single(v => v.Id == "1.21.4");
        Click(w, Part<Button>(w, "PART_Verb"));

        Assert.True(vm.Busy);
        Assert.Contains("busy", Part<Button>(w, "PART_Verb").Classes);
        Assert.Contains("Backing up first…", Words(w));
        Assert.False(Part<Button>(w, "PART_Cancel").IsEffectivelyEnabled);
        w.KeyPressQwerty(PhysicalKey.Escape, RawInputModifiers.None); Shot.Settle(100);
        w.Close(); Shot.Settle(100);
        Assert.True(w.IsVisible);
        backup.SetResult();
        Assert.True(Shot.Until(() => !w.IsVisible));
    }

    [AvaloniaFact]
    public void AListThatFailsCanBeAskedForAgain()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        ChangeVersionViewModel.ListVersions = _ => Task.FromException<List<VersionInfo>>(new HttpRequestException("No internet."));
        var vm = new ChangeVersionViewModel(Paper());
        var w = new ChangeVersionWindow(vm); w.Show(); Shot.Settle(250);
        Assert.Equal("No internet.", vm.LoadError); Assert.False(vm.NoVersions); Assert.False(vm.ApplyCommand.CanExecute(null));
        Assert.Contains("Couldn't load versions", Words(w));
        Fits(w, "change-noload"); Picture(w, "change-noload");
        Versions("1.21.1");
        Click(w, w.GetVisualDescendants().OfType<Button>().Single(b => b.Content as string == "Try again" && b.IsEffectivelyVisible));
        Assert.False(vm.HasLoadError); Assert.Equal("1.21.1", vm.Selected?.Id);
        w.Close();
    }

    [AvaloniaFact]
    public void TheListShowsItIsBeingFetched()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        var list = new TaskCompletionSource<List<VersionInfo>>();
        ChangeVersionViewModel.ListVersions = _ => list.Task;
        var vm = new ChangeVersionViewModel(Paper());
        var w = new ChangeVersionWindow(vm); w.Show(); Shot.Settle(200);
        Assert.True(vm.Loading); Assert.False(vm.NoVersions); Assert.False(vm.ApplyCommand.CanExecute(null));
        Assert.Contains(w.GetVisualDescendants().OfType<Skeleton>(), s => s.IsEffectivelyVisible);
        w.Close();
    }

    // ---- move to OMNIHost ---------------------------------------------------------------------

    static ServerRecord WithWorld(int players = 1)
    {
        var rec = Paper();
        var world = Path.Combine(rec.Path, "world");
        Directory.CreateDirectory(Path.Combine(world, "players", "data"));
        File.WriteAllText(Path.Combine(world, "level.dat"), "L");
        for (var i = 0; i < players; i++) File.WriteAllText(Path.Combine(world, "players", "data", $"11111111-1111-1111-1111-11111111111{i}.dat"), "inv");
        File.WriteAllText(Path.Combine(rec.Path, "ops.json"), "[{\"uuid\":\"11111111-1111-1111-1111-111111111110\",\"name\":\"Steve\",\"level\":4}]");
        Directory.CreateDirectory(Path.Combine(rec.Path, "plugins"));
        File.WriteAllText(Path.Combine(rec.Path, "plugins", "a.jar"), "x");
        return rec;
    }

    [AvaloniaFact]
    public async Task MoveShowsWhatIsCopiedAndMakesTheNewServerOnPress()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        var rec = WithWorld();
        string? madeIn = null;
        MoveToOmniHostViewModel.EnsureEngine = _ => Task.FromResult("/engine/pumpkin");
        MoveToOmniHostViewModel.Perform = (_, dest, _) => { madeIn = dest; return Task.CompletedTask; };
        var vm = new MoveToOmniHostViewModel(rec, () => false);
        var w = new MoveToOmniHostWindow(vm); w.Show();
        await vm.Loaded; Shot.Settle(250);

        Assert.Equal("Survival SMP (OMNIHost)", vm.NewName);
        foreach (var words in new[] { "Move to OMNIHost", "“Survival SMP” is copied into a new OMNIHost server. This one is not changed.", "What is copied", "Player lists: ops",
            "Name of the new server", "Made next to the old one" })
            Assert.Contains(words, Words(w));
        Assert.Contains(vm.Copied, l => l.StartsWith("Your world (") && l.Contains("then updated to Minecraft " + PumpkinEngine.MinecraftVersion));
        Assert.Contains("Settings: port 25565, 20 players, survival, normal, online mode", vm.Copied);
        Assert.Contains("1 player: inventory, position, stats and advancements", vm.Copied);
        Assert.Contains("The OMNIHost icon", vm.Copied);
        Assert.StartsWith("Your Java server is not changed. It stays as your backup. Both use port 25565", vm.Warning);
        Assert.True(vm.HasLeftBehind);
        Assert.DoesNotContain(MoveToOmniHostViewModel.StopFirst, Words(w));
        Fits(w, "move"); Picture(w, "move");

        vm.NewName = "  Fast one ";
        Click(w, Part<Button>(w, "PART_Verb"));
        Assert.Equal(Path.Combine(Path.GetDirectoryName(rec.Path)!, "Fast one"), madeIn);
        var made = AppServices.Store.All.Single(r => r.Id == vm.CreatedId);
        Assert.Equal(("Fast one", ServerType.OmniHost, "/engine/pumpkin", "", rec.RamMB), (made.Name, made.ServerType, made.LaunchTarget, made.JavaPath, made.RamMB));
        Assert.True(Shot.Until(() => !w.IsVisible));
    }

    [AvaloniaFact]
    public async Task MoveWaitsForTheJavaServerToStop()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        var rec = WithWorld();
        var running = true;
        var vm = new MoveToOmniHostViewModel(rec, () => running);       // the engine and copy would throw if they were reached
        var w = new MoveToOmniHostWindow(vm); w.Show();
        await vm.Loaded; Shot.Settle(250);
        Assert.False(vm.MoveCommand.CanExecute(null));
        Assert.False(Part<Button>(w, "PART_Verb").IsEffectivelyEnabled);
        Assert.Contains(MoveToOmniHostViewModel.StopFirst, Words(w));
        Fits(w, "move-running"); Picture(w, "move-running");

        running = false; vm.RefreshRunning(); Shot.Settle(100);
        Assert.True(vm.MoveCommand.CanExecute(null));
        running = true;                                                  // started again just before the press
        vm.MoveCommand.Execute(null); Shot.Settle(100);
        Assert.Equal("", vm.Error); Assert.Null(vm.CreatedId);
        w.Close();
    }

    [AvaloniaFact]
    public async Task AFailedMoveKeepsTheNameAndAddsNothing()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        var rec = WithWorld();
        MoveToOmniHostViewModel.EnsureEngine = _ => Task.FromResult("/engine/pumpkin");
        MoveToOmniHostViewModel.Perform = (_, _, _) => Task.FromException(new OmniHostTransfer.TransferException("Not enough free space."));
        var vm = new MoveToOmniHostViewModel(rec, () => false);
        var w = new MoveToOmniHostWindow(vm); w.Show();
        await vm.Loaded; Shot.Settle(250);
        vm.NewName = "Mine";
        var before = AppServices.Store.All.Count;
        Click(w, Part<Button>(w, "PART_Verb"));
        Assert.True(w.IsVisible); Assert.False(vm.Busy);
        Assert.Equal(("Not enough free space.", "Mine"), (vm.Error, vm.NewName));
        Assert.Equal(before, AppServices.Store.All.Count);
        Fits(w, "move-failed"); Picture(w, "move-failed");

        vm.NewName = "../elsewhere";                                     // a name is one folder, never a path
        Click(w, Part<Button>(w, "PART_Verb"));
        Assert.Contains("Unsafe file name", vm.Error);
        vm.NewName = "   ";
        Assert.False(vm.MoveCommand.CanExecute(null));
        w.Close();
    }

    [AvaloniaFact]
    public async Task MoveWithoutAWorldSaysSoAndOffersOnlyClose()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        var vm = new MoveToOmniHostViewModel(Paper(), () => false);
        var w = new MoveToOmniHostWindow(vm); w.Show();
        await vm.Loaded; Shot.Settle(250);
        Assert.Null(vm.VerbNow); Assert.False(vm.Ready);
        Assert.Contains("No world found", vm.Error);
        Assert.Equal("Close", Part<Button>(w, "PART_Cancel").Content);
        Assert.False(Part<Button>(w, "PART_Verb").IsVisible);
        Fits(w, "move-noworld"); Picture(w, "move-noworld");
        w.Close();
    }

    [AvaloniaFact]
    public async Task TheDefaultNameIsAFolderThatIsNotThere()
    {
        using var t = Shot.Seed(); using var fakes = new Fakes();
        var rec = WithWorld();
        Directory.CreateDirectory(Path.Combine(Path.GetDirectoryName(rec.Path)!, "Survival SMP (OMNIHost)"));
        var vm = new MoveToOmniHostViewModel(rec, () => false);
        await vm.Loaded;
        Assert.Equal("Survival SMP (OMNIHost 2)", vm.NewName);
    }

    [AvaloniaFact]
    public async Task MovingFromTheMenuOrSettingsOpensTheWindow()
    {
        using var t = Shot.Seed();
        var dialogs = new FakeDialogs(); Dialogs.Current = dialogs;
        var rec = AppServices.Store.All[1];
        Assert.Null(await ServerActions.MoveToOmniHostAsync(rec));
        Assert.Equal([rec.Id], dialogs.MoveAsked);
        Assert.Empty(dialogs.Asked);                                     // no confirm box any more
    }
}
