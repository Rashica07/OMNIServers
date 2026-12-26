using Avalonia;
using Avalonia.Media.Imaging;
using CraftPanel.App.Controls;
using CraftPanel.App.Services;
using CraftPanel.Core;
using CraftPanel.Core.Addons;
using Step = CraftPanel.Core.CreateFlow.Step;

namespace CraftPanel.App.ViewModels;

/// <summary>Something to choose one of: a card or a row.</summary>
public abstract class PickItem : ViewModelBase
{
    bool _on;
    public bool On { get => _on; set => Set(ref _on, value); }
}

/// <summary>A card in the first step, or a game mode.</summary>
public sealed class PickCard(string id, string name, string icon, string blurb, string? tag = null, int speed = 0, bool plugins = false, bool mods = false, string? cannot = null) : PickItem
{
    public string Id { get; } = id;
    public string Name { get; } = name;
    public string Icon { get; } = icon;
    public string Blurb { get; } = blurb;
    public string? Tag { get; } = tag;
    public string? Cannot { get; } = cannot;
    public bool Can => Cannot is null;
    public double Fade => Can ? 1 : .4;
    public bool HasFacts => Can && speed > 0;
    public IReadOnlyList<double> Bars { get; } = [.. Enumerable.Range(1, 5).Select(i => i <= speed ? 1.0 : 0)];
    public string PluginsIcon => plugins ? "check" : "x";
    public string ModsIcon => mods ? "check" : "x";
    public double PluginsFade => plugins ? 1 : .55;
    public double ModsFade => mods ? 1 : .55;
    /// <summary>What a screen reader says.</summary>
    public string Spoken => string.Join(". ", new[] { Name, Tag, Blurb }.Where(s => s is not null)) + (Cannot is { } why ? " " + why
        : speed > 0 ? $" Speed {speed} of 5. {(plugins ? "Takes" : "No")} plugins, {(mods ? "takes" : "no")} mods." : "");
}

public sealed record PickGroup(string Title, IReadOnlyList<PickCard> Cards, string Rows);

/// <summary>A version or a modpack. The window's lists are drawn while you scroll, so each row knows its own corners.</summary>
public abstract class PickRow : PickItem
{
    CornerRadius _corners;
    public CornerRadius Corners { get => _corners; private set => Set(ref _corners, value); }

    public static void Round<T>(IReadOnlyList<T> rows, T? chosen) where T : PickRow
    {
        var at = chosen is null ? -1 : rows.ToList().IndexOf(chosen);
        for (var i = 0; i < rows.Count; i++)
        {
            var (top, bottom) = SideList.Corners(i, rows.Count, at);
            rows[i].Corners = new CornerRadius(top, top, bottom, bottom);
            rows[i].On = i == at;
        }
    }
}

public sealed class VersionRow(VersionInfo v) : PickRow
{
    public string Id { get; } = v.Id;
    public string Kind { get; } = v.Kind;
    public bool IsStable => Kind == "release";
}

public sealed class PackRow : PickRow
{
    Bitmap? _icon;
    public ModpackHit Hit { get; }
    public PackRow(ModpackHit hit) { Hit = hit; _ = Load(); }
    async Task Load() { var b = await ImageCache.LoadAsync(Hit.IconUrl); Ui.Post(() => { _icon = b; Raise(nameof(Icon)); }); }
    public string Title => Hit.Title;
    public string Description => Hit.Description;
    public Bitmap? Icon => _icon;
}

/// <summary>
/// What is chosen and typed in the "New server" window, and what happens when Next and Create are pressed.
/// <c>CreateModel.swift</c> in the Mac app does the same things in the same order.
/// </summary>
public sealed class CreateWizardViewModel : ViewModelBase
{
    /// <summary>What the window needs from outside, replaced in tests.</summary>
    public sealed class Outside
    {
        public Func<Loader, CancellationToken, Task<List<VersionInfo>>> Versions { get; init; } = Provisioner.ListVersionsAsync;
        public Func<string, CancellationToken, Task<List<ModpackHit>>> Packs { get; init; } = (q, ct) => Modpacks.SearchAsync(q, ct: ct);
        public Func<CreateOrder, IProgress<ProvisionProgress>, CancellationToken, Task<ServerRecord>> Make { get; init; } = (o, p, ct) => ServerMaker.MakeAsync(o, p, ct);
        public Func<SystemMemory> Memory { get; init; } = SystemMemory.Current;
        public string Folder { get; init; } = AppPaths.DefaultServersDir;
        public bool Mac { get; init; } = OperatingSystem.IsMacOS();
    }

    readonly Outside _out;
    readonly CancellationTokenSource _closed = new();
    Step _step = Step.Type;
    string _choice = "paper";
    CreateFlow.GameMode _mode = CreateFlow.GameModes[0];
    VersionRow? _version;
    PackRow? _pack;
    string? _typedName;
    string _parent, _java;
    double _ram = AppServices.Settings.DefaultRamMB;
    int _players = 4;
    bool _follow = true, _eula, _unstable, _loadingVersions, _loadingPacks, _refused, _asking;
    string _versionQuery = "", _packQuery = "", _seed = "", _motd = "", _gamemode = "survival", _difficulty = "normal";
    decimal? _maxPlayers = 20;
    string? _versionsError, _packsError, _error, _versionsOf;
    List<VersionRow> _all = [], _versions = [];
    List<PackRow> _packs = [];
    ProvisionProgress _progress = new("", "", null);
    int _packSearch;

    /// <summary>The finished server's id (set when it succeeds).</summary>
    public Guid? CreatedId { get; private set; }
    public event Action? RequestClose;

    public CreateWizardViewModel(WizardMode mode, Outside? outside = null)
    {
        _out = outside ?? new();
        _parent = _out.Folder; _java = AppServices.Settings.DefaultJava;
        Groups = [.. CreateFlow.Groups.Select(g => new PickGroup(g.Title, [.. g.Choices.Select(c => new PickCard(c.Id, c.Name, c.Icon, c.Blurb, c.Tag, c.Speed, c.Plugins, c.Mods, CreateFlow.Cannot(c.Id, _out.Mac)))], string.Join(',', g.Rows)))];
        Modes = [.. CreateFlow.GameModes.Select(m => new PickCard(m.Id, m.Name, m.Icon, m.Blurb))];
        PickCommand = new RelayCommand(o => { if (o is PickCard c) { if (Modes.Contains(c)) Mode = CreateFlow.GameModes[Modes.IndexOf(c)]; else Choice = c.Id; } });
        NextCommand = new RelayCommand(Next, () => CanNext);
        BackCommand = new RelayCommand(Back, () => Place > 0 && Step != Step.Working);
        CloseCommand = new RelayCommand(() => { if (Step != Step.Working) RequestClose?.Invoke(); });
        RetryVersionsCommand = new RelayCommand(() => _ = LoadVersionsAsync(again: true));
        SearchPacksCommand = new RelayCommand(() => _ = SearchPacksAsync());
        ChangeFolderCommand = new AsyncCommand(async () => { if (await Dialogs.Current.PickFolderAsync("Where should the server's folder go?") is { } f) Parent = f; });
        switch (mode)
        {
            case WizardMode.Modpack: _choice = "modpack"; _step = Step.Pack; _ = SearchPacksAsync(); break;
            case WizardMode.QuickStart: _choice = "gamemode"; _step = Step.Mode; break;
        }
        Mark();
    }

    // ---- the steps --------------------------------------------------------------------------

    public Step Step => _step;
    public Step[] Steps => CreateFlow.Steps(_choice);
    /// <summary>0 for the first step.</summary>
    public int Place => Array.IndexOf(Steps, _step) is var i and >= 0 ? i : Steps.Length - 1;
    public int StepCount => Steps.Length;
    public bool Last => _step == Step.Setup;
    public bool IsType => _step == Step.Type;
    public bool IsVersion => _step == Step.Version;
    public bool IsMode => _step == Step.Mode;
    public bool IsPack => _step == Step.Pack;
    public bool IsSetup => _step == Step.Setup;
    public bool IsWorking => _step == Step.Working;
    public bool IsChoosing => !IsWorking;
    /// <summary>Enter presses Next, but not where it already means "search".</summary>
    public bool EnterGoesOn => _step != Step.Pack;
    public string Title => CreateFlow.Title(_step, _choice, _mode, Name.Trim());
    public string Hint => CreateFlow.Hint(_step);
    public string? Missing => CreateFlow.Missing(_step, IsPack ? _pack is not null : _version is not null, IsPack ? _loadingPacks : _loadingVersions, Name, _eula, _choice);
    public string BarText => Missing ?? $"Step {Place + 1} of {StepCount}";
    public string BarSpoken => $"Step {Place + 1} of {StepCount}. {Missing}";
    public string NextText => Last ? "Create server" : "Next";
    bool CanNext => Missing is null && !IsWorking && !_asking;

    public RelayCommand PickCommand { get; }
    public RelayCommand NextCommand { get; }
    public RelayCommand BackCommand { get; }
    public RelayCommand CloseCommand { get; }
    public RelayCommand RetryVersionsCommand { get; }
    public RelayCommand SearchPacksCommand { get; }
    public AsyncCommand ChangeFolderCommand { get; }

    void Next()
    {
        if (!CanNext) return;
        if (Last) _ = CreateAsync(); else Go(Steps[Place + 1]);
    }

    void Back() { if (Place > 0 && !IsWorking) Go(Steps[Place - 1]); }

    void Go(Step s)
    {
        _step = s; _error = null; _refused = false;
        RaiseAll();
        if (s == Step.Version) _ = LoadVersionsAsync();
        if (s == Step.Pack) _ = SearchPacksAsync();
    }

    /// <summary>Nearly everything on screen follows the step and the choice, so all of it is read again.</summary>
    void RaiseAll() { Mark(); Raise(""); RaiseBar(); }

    void RaiseBar()
    {
        foreach (var n in new[] { nameof(Missing), nameof(BarText), nameof(BarSpoken) }) Raise(n);
        NextCommand.RaiseCanExecuteChanged(); BackCommand.RaiseCanExecuteChanged();
    }

    // ---- choosing ---------------------------------------------------------------------------

    public IReadOnlyList<PickGroup> Groups { get; }
    public List<PickCard> Modes { get; }

    void Mark()
    {
        foreach (var c in Groups.SelectMany(g => g.Cards)) c.On = c.Id == _choice;
        foreach (var c in Modes) c.On = c.Id == _mode.Id;
    }

    public string Choice { get => _choice; set { if (CreateFlow.Cannot(value, _out.Mac) is null && _choice != value) { _choice = value; RaiseAll(); } } }
    public CreateFlow.GameMode Mode { get => _mode; set { if (_mode != value) { _mode = value; RaiseAll(); } } }

    public VersionRow? Version { get => _version; set { if (value != _version) { _version = value; PickRow.Round(_versions, value); Raise(); RaiseBar(); } } }
    public PackRow? Pack { get => _pack; set { if (value != _pack) { _pack = value; PickRow.Round(_packs, value); Raise(); RaiseBar(); } } }

    // ---- versions ---------------------------------------------------------------------------

    public IReadOnlyList<VersionRow> Versions => _versions;
    public bool Unstable { get => _unstable; set { if (Set(ref _unstable, value)) Filter(); } }
    public string VersionQuery { get => _versionQuery; set { if (Set(ref _versionQuery, value ?? "")) Filter(); } }
    public bool LoadingVersions => _loadingVersions;
    public string? VersionsError => _versionsError;
    public bool NoVersion => !_loadingVersions && _versionsError is null && _versions.Count == 0;
    public bool ShowVersions => !_loadingVersions && _versions.Count > 0;

    /// <summary>What is chosen is always something you can see, so Next never takes a version the search has hidden.</summary>
    void Filter()
    {
        var q = _versionQuery.Trim();
        _versions = [.. _all.Where(v => (_unstable || v.IsStable) && (q.Length == 0 || v.Id.Contains(q, StringComparison.OrdinalIgnoreCase)))];
        if (_version is null || !_versions.Contains(_version)) _version = _versions.FirstOrDefault(v => v.IsStable) ?? _versions.FirstOrDefault();
        PickRow.Round(_versions, _version);
        foreach (var n in new[] { nameof(Versions), nameof(Version), nameof(LoadingVersions), nameof(VersionsError), nameof(NoVersion), nameof(ShowVersions), nameof(VersionQuery) }) Raise(n);
        RaiseBar();
    }

    public async Task LoadVersionsAsync(bool again = false)
    {
        if (!Enum.TryParse<Loader>(_choice, ignoreCase: true, out var loader) || !again && _versionsOf == _choice) return;
        var mine = _versionsOf = _choice;
        _all = []; _version = null; _versionsError = null; _versionQuery = ""; _loadingVersions = true;
        Filter();
        try
        {
            var list = await _out.Versions(loader, _closed.Token);
            if (_versionsOf != mine) return;        // another type was picked meanwhile: this answer is late
            _all = [.. list.Select(v => new VersionRow(v))];
        }
        catch (Exception e)
        {
            if (_versionsOf != mine) return;
            _versionsError = e.Message; _versionsOf = null;
        }
        _loadingVersions = false;
        Filter();
    }

    // ---- modpacks ---------------------------------------------------------------------------

    public IReadOnlyList<PackRow> Packs => _packs;
    public string PackQuery { get => _packQuery; set => Set(ref _packQuery, value ?? ""); }
    public bool LoadingPacks => _loadingPacks;
    public string? PacksError => _packsError;
    public bool NoPack => !_loadingPacks && _packsError is null && _packs.Count == 0;
    public bool ShowPacks => !_loadingPacks && _packs.Count > 0;

    public async Task SearchPacksAsync()
    {
        var mine = ++_packSearch;
        _loadingPacks = true; _packsError = null; RaisePacks();
        List<PackRow> rows = []; string? wrong = null;
        try { rows = [.. (await _out.Packs(_packQuery.Trim(), _closed.Token)).Select(h => new PackRow(h))]; }
        catch (Exception e) { wrong = e.Message; }
        if (mine != _packSearch) return;
        _packs = rows; _packsError = wrong; _loadingPacks = false;
        _pack = rows.FirstOrDefault(p => p.Hit.ProjectId == _pack?.Hit.ProjectId);
        PickRow.Round(_packs, _pack);
        RaisePacks();
    }

    void RaisePacks()
    {
        foreach (var n in new[] { nameof(Packs), nameof(Pack), nameof(LoadingPacks), nameof(PacksError), nameof(NoPack), nameof(ShowPacks) }) Raise(n);
        RaiseBar();
    }

    // ---- setup ------------------------------------------------------------------------------

    /// <summary>Follows the choice until somebody types a name.</summary>
    public string Name
    {
        get => _typedName ?? CreateFlow.Name(_choice, _mode, _pack?.Title);
        set { if (value is not null && value != Name) { _typedName = value; Raise(); Raise(nameof(Dir)); Raise(nameof(Where)); RaiseBar(); } }
    }
    public string Parent { get => _parent; set { if (Set(ref _parent, value)) { Raise(nameof(Dir)); Raise(nameof(Where)); } } }
    public string Dir => CreateFlow.Folder(Name.Trim(), _parent);
    /// <summary>The folder as it is shown: "~" for the home folder, but not on Windows, where nobody knows that sign.</summary>
    public string Where => Environment.GetFolderPath(Environment.SpecialFolder.UserProfile) is { Length: > 0 } home && !OperatingSystem.IsWindows() && Dir.StartsWith(home + "/") ? "~" + Dir[home.Length..] : Dir;
    public string Java { get => _java; set => Set(ref _java, value ?? ""); }
    public double RamMB { get => _ram; set => Set(ref _ram, value); }
    public int Players { get => _players; set => Set(ref _players, value); }
    public bool Follow { get => _follow; set => Set(ref _follow, value); }
    public string Seed { get => _seed; set => Set(ref _seed, value ?? ""); }
    public string Motd { get => _motd; set => Set(ref _motd, value ?? ""); }
    public string Gamemode { get => _gamemode; set { if (value is not null) Set(ref _gamemode, value); } }
    public string Difficulty { get => _difficulty; set { if (value is not null) Set(ref _difficulty, value); } }
    public decimal? MaxPlayers { get => _maxPlayers; set => Set(ref _maxPlayers, value); }
    public static string[] Gamemodes => ServerSettingsViewModel.Gamemodes;
    public static string[] Difficulties => ServerSettingsViewModel.Difficulties;

    public bool NeedsJava => CreateFlow.NeedsJava(_choice);
    public bool HasWorldSettings => CreateFlow.HasWorldSettings(_choice);
    public bool ShowEula => IsSetup && CreateFlow.NeedsEula(_choice);
    /// <summary>Never ticked by the app, and forgotten with the window.</summary>
    public bool EulaAccepted { get => _eula; set { if (Set(ref _eula, value)) RaiseBar(); } }

    public RamKind RamKind => _choice switch
    {
        "omnihost" or "bedrock" => RamKind.Bedrock,
        "modpack" => RamKind.Modpack,
        "forge" or "neoforge" => RamKind.Modded,
        "gamemode" when _mode.Minigame => RamKind.Minigame,
        _ => RamKind.VanillaLike,
    };
    /// <summary>Memory that running servers already take.</summary>
    public int OthersMB => AppServices.Store.All.Where(s => AppServices.Processes.IsRunning(s.Id)).Sum(s => (int)s.RamMB);

    // ---- create -----------------------------------------------------------------------------

    public string? Error => _error;
    public bool HasError => IsSetup && _error is not null;
    public bool Refused => IsSetup && _refused;
    public static string RefusedText => CreatePermission.Refused;
    public string Progress => _progress.Line;
    public bool Indeterminate => _progress.Pct is null;
    public double Pct => _progress.Pct ?? 0;

    async Task CreateAsync()
    {
        _error = null; _refused = false; _asking = true; RaiseAll();
        try
        {
            var warnings = NeedsJava ? RamAdvisor.Warnings((int)RamMB, RamKind, Players, _out.Memory(), OthersMB) : [];
            if (warnings.Count > 0 && !await Dialogs.Current.ConfirmAsync("This PC might struggle with this server", string.Join("\n\n", warnings.Select(w => w.Message)), "Create anyway", icon: "alert", cancelText: "Go back")) return;
            if (!await AskDownloadAsync(NeedsJava)) { _refused = true; return; }
        }
        finally { _asking = false; RaiseAll(); }
        await MakeAsync();
    }

    /// <summary>True when it may be downloaded, after asking the first time.</summary>
    public static async Task<bool> AskDownloadAsync(bool java)
    {
        var s = AppServices.Settings;
        if (!CreatePermission.MustAsk(AppServices.Store.All.Count > 0, s.CreateAllowed)) return true;
        if (!await Dialogs.Current.AskDownloadAsync(java)) return false;
        s.CreateAllowed = true; s.Save();
        return true;
    }

    public async Task MakeAsync()
    {
        if (!IsSetup || Missing is not null) return;
        var order = new CreateOrder(_choice, _version?.Id, _mode, _pack?.Hit.ProjectId, Name.Trim(), Dir, (uint)RamMB, Java,
            new(Seed, Gamemode, Difficulty, Motd, (int)(MaxPlayers ?? 20)), AppServices.Store.TakenPorts(), _eula);
        _progress = new("", "Getting ready…", null); _step = Step.Working; _error = null; RaiseAll();
        try
        {
            var rec = await _out.Make(order, new Progress<ProvisionProgress>(p => { _progress = p; Raise(nameof(Progress)); Raise(nameof(Pct)); Raise(nameof(Indeterminate)); }), _closed.Token);
            AppServices.Store.Add(rec);
            CreatedId = rec.Id;
            ToastService.Shared.Show($"{rec.Name} is ready", "Press Start to launch it.", "check-circle", "ok");
            RequestClose?.Invoke();
        }
        catch (Exception) when (_closed.IsCancellationRequested) { }        // the window was closed: nobody is waiting for it
        catch (Exception e)
        {
            // A download that takes too long is reported as "cancelled", which would say nothing here.
            _error = e is OperationCanceledException ? "The download took too long. Check your internet connection and try again." : e.Message;
            _step = Step.Setup; RaiseAll();
        }
    }

    public void Cancel() => _closed.Cancel();
}
