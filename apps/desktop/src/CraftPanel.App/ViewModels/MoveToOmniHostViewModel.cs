using System.Collections.ObjectModel;
using CraftPanel.App.Services;
using CraftPanel.Core;
using CraftPanel.Core.Adapters;

namespace CraftPanel.App.ViewModels;

/// <summary>"Move to OMNIHost": what is copied, what isn't, and the copy. The Java server stays exactly as it is.
/// The same window as <c>TransferToOmniHostSheet</c> in the Mac app.</summary>
public sealed class MoveToOmniHostViewModel : ViewModelBase
{
    public const string Title = "Move to OMNIHost";
    public const string Verb = "Move to OMNIHost";
    public const string StopFirst = "Stop the Java server first so its world isn't copied half-written.";
    public static string LineFor(string name) => $"“{name}” is copied into a new OMNIHost server. This one is not changed.";

    /// <summary>Gets the engine, downloading it if it is missing. Tests give their own.</summary>
    public static Func<IProgress<ProvisionProgress>, Task<string>> EnsureEngine { get; set; } = p => PumpkinEngine.EnsureInstalledAsync(p);
    /// <summary>The copy itself.</summary>
    public static Func<OmniHostTransfer.Plan, string, IProgress<string>, Task> Perform { get; set; } = (plan, dest, p) => OmniHostTransfer.PerformAsync(plan, dest, null, p);

    readonly ServerRecord _server;
    readonly Func<bool> _running;
    OmniHostTransfer.Plan? _plan;
    string _newName = "", _progress = "", _error = "";
    bool _busy, _looking = true;

    public event Action? RequestClose;

    public MoveToOmniHostViewModel(ServerRecord server, Func<bool> running)
    {
        _server = server; _running = running;
        MoveCommand = new AsyncCommand(MoveAsync, () => _plan is not null && !_busy && !Running && NewName.Trim().Length > 0);
        Loaded = LookAsync();
    }

    public Task Loaded { get; }
    /// <summary>The new server, once it is made.</summary>
    public Guid? CreatedId { get; private set; }
    public string Line => LineFor(_server.Name);
    public bool Looking { get => _looking; private set => Set(ref _looking, value); }
    public bool Ready => _plan is not null;
    public string? VerbNow => !Looking && _plan is null ? null : Verb;
    public bool Running => _running();

    public ObservableCollection<string> Copied { get; } = [];
    public string LeftBehind => _plan is { } p && p.ModCount + p.PluginCount > 0 ? OmniHostTransfer.LeftBehindSummary(p) : "";
    public bool HasLeftBehind => LeftBehind.Length > 0;
    public string Warning => _plan is { } p
        ? $"Your Java server is not changed. It stays as your backup. Both use port {p.Settings.Port}, so stop one before starting the other. OMNIHost is experimental: mobs and villagers aren't finished yet." : "";

    public string NewName { get => _newName; set { if (Set(ref _newName, value)) MoveCommand.RaiseCanExecuteChanged(); } }
    public string Progress { get => _progress; private set { Set(ref _progress, value); Raise(nameof(HasProgress)); } }
    public bool HasProgress => _progress.Length > 0;
    public bool Busy { get => _busy; private set { Set(ref _busy, value); Raise(nameof(Idle)); MoveCommand.RaiseCanExecuteChanged(); } }
    public bool Idle => !_busy;
    public string Error { get => _error; private set => Set(ref _error, value); }
    public AsyncCommand MoveCommand { get; }

    /// <summary>The server started or stopped while the window was open.</summary>
    public void RefreshRunning() { Raise(nameof(Running)); MoveCommand.RaiseCanExecuteChanged(); }

    string Source => _server.Path.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
    string Parent => Path.GetDirectoryName(Source) ?? Source;

    /// <summary>"Name (OMNIHost)", with a number when a folder of that name is there, and nothing a folder can't be called.</summary>
    string FreeName()
    {
        var clean = string.Concat(_server.Name.Split(Path.GetInvalidFileNameChars().Concat(['/', '\\']).ToArray())).Trim();
        if (clean.Length == 0) clean = Path.GetFileName(Source);
        var name = clean + " (OMNIHost)";
        for (var i = 2; Directory.Exists(Path.Combine(Parent, name)); i++) name = $"{clean} (OMNIHost {i})";
        return name;
    }

    async Task LookAsync()
    {
        try
        {
            if (!OmniHostTransfer.CanTransfer(_server.ServerType)) throw new OmniHostTransfer.TransferException("Only Java servers can be moved to OMNIHost.");
            var (dir, name) = (_server.Path, _server.Name);
            var plan = await Task.Run(() => OmniHostTransfer.MakePlan(dir, name));
            var s = plan.Settings;
            Copied.Add($"Your world ({OmniHostTransfer.Format(plan.WorldBytes)}), copied, then updated to Minecraft {PumpkinEngine.MinecraftVersion}");
            Copied.Add($"Settings: port {s.Port}, {s.MaxPlayers} players, {s.Gamemode}, {s.Difficulty}, {(s.OnlineMode ? "online" : "offline")} mode");
            if (plan.PlayerCount > 0) Copied.Add($"{plan.PlayerCount} player{(plan.PlayerCount == 1 ? "" : "s")}: inventory, position, stats and advancements");
            if (plan.Lists.Count > 0) Copied.Add("Player lists: " + string.Join(", ", plan.Lists.Select(l => l.Replace(".json", ""))));
            Copied.Add(plan.HasIcon ? "Your server icon" : "The OMNIHost icon");
            NewName = FreeName();
            _plan = plan;
        }
        catch (Exception e) { Error = e.Message; }
        _looking = false;
        foreach (var n in new[] { nameof(Looking), nameof(Ready), nameof(VerbNow), nameof(LeftBehind), nameof(HasLeftBehind), nameof(Warning) }) Raise(n);
        MoveCommand.RaiseCanExecuteChanged();
    }

    async Task MoveAsync()
    {
        if (_plan is not { } plan || Busy) return;
        // looked at again at the moment of the press: a server started meanwhile would be copied half-written
        if (Running) { RefreshRunning(); return; }
        Busy = true; Error = "";
        try
        {
            var name = NewName.Trim();
            var dest = Path.Combine(Parent, FileOps.SafeFileName(name));
            Progress = "Preparing the OMNIHost engine…";
            var engine = await EnsureEngine(new Progress<ProvisionProgress>(p => { if (Busy) Progress = p.Message; }));
            await Perform(plan, dest, new Progress<string>(m => { if (Busy) Progress = m; }));
            var rec = new ServerRecord { Name = name, Path = dest, ServerType = ServerType.OmniHost, LaunchTarget = engine, McVersion = PumpkinEngine.MinecraftVersion, JavaPath = "", RamMB = _server.RamMB, Schedule = ScheduleConfig.For(ServerType.OmniHost) };
            AppServices.Store.Add(rec);
            CreatedId = rec.Id;
            ToastService.Shared.Show("Moved to OMNIHost", $"{rec.Name} is in your server list. Your Java server is unchanged.", "check-circle", "ok", null, 8);
            Busy = false;
            RequestClose?.Invoke();
        }
        catch (Exception e) { Error = e.Message; }
        finally { Busy = false; Progress = ""; }
    }
}
