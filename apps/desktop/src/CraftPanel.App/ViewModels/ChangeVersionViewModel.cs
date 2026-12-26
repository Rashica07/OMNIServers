using System.Collections.ObjectModel;
using CraftPanel.App.Services;
using CraftPanel.Core;
using CraftPanel.Core.Backups;
using CraftPanel.Core.Java;

namespace CraftPanel.App.ViewModels;

public sealed class LoaderOption(Loader loader, Action<LoaderOption> pick) : ViewModelBase
{
    bool _chosen;
    public Loader Loader { get; } = loader;
    public string Label { get; } = loader.Label();
    public bool Chosen { get => _chosen; set => Set(ref _chosen, value); }
    public RelayCommand PickCommand => new(() => pick(this));
}

/// <summary>Swap a server's jar/loader in place — world, mods and configs untouched, a backup first. Vanilla, Paper and Fabric only.</summary>
public sealed class ChangeVersionViewModel : ViewModelBase
{
    readonly ServerRecord _rec;
    LoaderOption _loader;
    string _query = "", _message = "", _error = "", _loadError = "";
    bool _unstable, _loading, _busy;
    VersionRow? _selected;
    List<VersionRow> _all = [];

    public const string Title = "Change version or loader";
    public const string Line = "Only the server jar is replaced. Your world, mods, plugins and settings stay. A backup is taken first.";
    public const string Verb = "Change version";

    /// <summary>Where the versions come from. Tests give their own, so nobody on the internet is asked.</summary>
    public static Func<Loader, Task<List<VersionInfo>>> ListVersions { get; set; } = l => Provisioner.ListVersionsAsync(l);
    /// <summary>The backup taken before anything is replaced, as the Mac does: a change that fails can't be undone otherwise.</summary>
    public static Func<string, Task> BackUpFirst { get; set; } = dir => Task.Run(() =>
    {
        var backup = BackupManager.BackupNow(dir, "before version/loader change", "manual");
        if (!BackupManager.VerifyAndRecord(dir, backup.Id)) throw new ProvisionException("The safety backup failed verification — stopping before touching anything.");
    });
    /// <summary>Gets Java if it is missing and replaces the server jar.</summary>
    public static Func<ServerRecord, Loader, string, IProgress<ProvisionProgress>, Task<(Created Created, string Java)>> Swap { get; set; } = async (rec, loader, version, progress) =>
    {
        var java = await Provisioner.EnsureJavaAsync(rec.JavaPath, JavaProbe.RequiredJava(version), version, progress);
        return (await Provisioner.ChangeVersionAsync(rec.Path, rec.LaunchTarget, loader, version, null, java, progress), java);
    };

    public ObservableCollection<VersionRow> Versions { get; } = [];
    public LoaderOption[] Loaders { get; }
    public event Action? RequestClose;

    public ChangeVersionViewModel(ServerRecord rec)
    {
        _rec = rec;
        Loaders = [new(Loader.Vanilla, Choose), new(Loader.Paper, Choose), new(Loader.Fabric, Choose)];
        _loader = Loaders.FirstOrDefault(l => l.Loader.ServerType() == rec.ServerType) ?? Loaders[1];
        _loader.Chosen = true;
        ApplyCommand = new AsyncCommand(ApplyAsync, () => Selected is not null && !_busy && !_loading);
        RetryCommand = new AsyncCommand(LoadAsync, () => !_busy);
        _ = LoadAsync();
    }

    void Choose(LoaderOption option) { if (!_busy) SelectedLoader = option; }

    public LoaderOption SelectedLoader
    {
        get => _loader;
        set
        {
            if (!Set(ref _loader, value)) return;
            foreach (var l in Loaders) l.Chosen = l == value;
            _ = LoadAsync();
        }
    }
    public string Query { get => _query; set { if (Set(ref _query, value)) Filter(); } }
    public bool ShowUnstable { get => _unstable; set { if (Set(ref _unstable, value)) Filter(); } }
    public VersionRow? Selected { get => _selected; set { Set(ref _selected, value); Raise(nameof(Warning)); Raise(nameof(HasWarning)); ApplyCommand.RaiseCanExecuteChanged(); } }
    public bool Loading { get => _loading; private set { Set(ref _loading, value); Raise(nameof(NoVersions)); ApplyCommand.RaiseCanExecuteChanged(); } }
    public bool Busy { get => _busy; private set { Set(ref _busy, value); Raise(nameof(Idle)); ApplyCommand.RaiseCanExecuteChanged(); } }
    public bool Idle => !_busy;
    public string Message { get => _message; private set { Set(ref _message, value); Raise(nameof(HasMessage)); } }
    public bool HasMessage => _message.Length > 0;
    /// <summary>The versions couldn't be listed: said where the list would be, with a way to try again.</summary>
    public string LoadError { get => _loadError; private set { Set(ref _loadError, value); Raise(nameof(HasLoadError)); Raise(nameof(NoVersions)); } }
    public bool HasLoadError => _loadError.Length > 0;
    /// <summary>The change itself failed: said above the buttons, with what was chosen kept.</summary>
    public string Error { get => _error; private set { Set(ref _error, value); Raise(nameof(HasError)); } }
    public bool HasError => _error.Length > 0;
    public bool NoVersions => !_loading && _loadError.Length == 0 && Versions.Count == 0;
    public string Warning => Selected is { } v && _rec.McVersion is { Length: > 0 } now && Older(v.Id, now)
        ? $"Going back from {now} to {v.Id} can corrupt a world that was already opened in the newer version. Keep the backup." : "";
    public bool HasWarning => Warning.Length > 0;
    public AsyncCommand ApplyCommand { get; }
    public AsyncCommand RetryCommand { get; }

    /// <summary>Whether <paramref name="a"/> is an earlier release than <paramref name="b"/>: numbers between the dots.</summary>
    public static bool Older(string a, string b)
    {
        static int[] Parts(string v) => [.. v.Split('.').Select(p => int.TryParse(p, out var n) ? n : 0)];
        int[] x = Parts(a), y = Parts(b);
        for (var i = 0; i < Math.Max(x.Length, y.Length); i++)
        {
            int p = i < x.Length ? x[i] : 0, q = i < y.Length ? y[i] : 0;
            if (p != q) return p < q;
        }
        return false;
    }

    int _load;
    async Task LoadAsync()
    {
        var mine = ++_load;
        Selected = null; _all = []; Versions.Clear(); LoadError = ""; Error = ""; Loading = true;
        try
        {
            var list = (await ListVersions(_loader.Loader)).Select(v => new VersionRow(v)).ToList();
            if (mine != _load) return;      // another software was chosen meanwhile
            _all = list; Loading = false; Filter();
            Selected = Versions.FirstOrDefault(v => v.Id == _rec.McVersion) ?? Versions.FirstOrDefault(v => v.IsStable);
        }
        catch (Exception e) { if (mine != _load) return; Loading = false; LoadError = e.Message; }
    }

    void Filter()
    {
        var chosen = Selected?.Id;
        Versions.Clear();
        foreach (var v in _all.Where(v => (ShowUnstable || v.IsStable) && (Query.Trim().Length == 0 || v.Id.Contains(Query.Trim(), StringComparison.OrdinalIgnoreCase))).Take(200)) Versions.Add(v);
        Selected = Versions.FirstOrDefault(v => v.Id == chosen);
        Raise(nameof(NoVersions));
    }

    async Task ApplyAsync()
    {
        if (Selected is not { } v || Busy) return;
        var loader = _loader.Loader;
        Busy = true; Error = "";
        var progress = new Progress<ProvisionProgress>(p => { if (Busy) Message = p.Message; });
        try
        {
            Message = "Backing up first…";
            await BackUpFirst(_rec.Path);
            var (created, java) = await Swap(_rec, loader, v.Id, progress);
            _rec.ServerType = created.ServerType; _rec.LaunchTarget = created.LaunchTarget; _rec.McVersion = created.McVersion; _rec.JavaPath = java;
            AppServices.Store.Update(_rec);
            ToastService.Shared.Show($"Switched to {loader.Label()} {v.Id}", "", "check-circle", "ok");
            Busy = false;
            RequestClose?.Invoke();
        }
        catch (Exception e) { Error = e.Message; }
        finally { Busy = false; Message = ""; }
    }
}
