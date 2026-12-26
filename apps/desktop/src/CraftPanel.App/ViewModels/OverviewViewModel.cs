using CraftPanel.App.Services;
using CraftPanel.Core;
using CraftPanel.Core.Adapters;

namespace CraftPanel.App.ViewModels;

/// <summary>The fleet landing page: totals and one card per server.</summary>
public sealed class OverviewViewModel : ViewModelBase
{
    readonly MainViewModel _main;
    public OverviewViewModel(MainViewModel main)
    {
        _main = main;
        OpenCommand = new RelayCommand(o => { if (o is ServerItemViewModel s) _main.Open(s.Id, s.Status == ServerStatus.Crashed ? ServerSection.Console : null); });
        SeeCrashCommand = new RelayCommand(() => { if (Crashed.FirstOrDefault() is { } s) _main.Open(s.Id, ServerSection.Console); });
        StartAllCommand = Job(ServerJob.Start, () => _main.Servers, all: true);
        StopAllCommand = Job(ServerJob.Stop, () => _main.Servers, all: true);
        StartTickedCommand = Job(ServerJob.Start, () => Ticked);
        StopTickedCommand = Job(ServerJob.Stop, () => Ticked);
        BackUpTickedCommand = Job(ServerJob.BackUp, () => Ticked);
        ClearTicksCommand = new RelayCommand(ClearTicks);
        QuickCreateCommand = new AsyncCommand(QuickCreateAsync, () => !QuickBusy && QuickEula);
        BrowseCommand = new RelayCommand(() => _main.NewServerCommand.Execute(null));
        AppServices.Processes.StateChanged += _ => Ui.Post(Refresh);
    }

    public IEnumerable<ServerItemViewModel> Servers => _main.Servers;
    public bool HasServers => _main.Servers.Count > 0;
    public bool Empty => !HasServers;
    /// <summary>From two servers up there are boxes to tick, and buttons for all of them.</summary>
    public bool Several => _main.Servers.Count > 1;
    public int Total => _main.Servers.Count;
    public int Running => _main.Servers.Count(s => s.IsRunning);
    public int PlayersOnline => _main.Servers.Sum(s => s.IsRunning ? s.OnlineCount : 0);
    public string Greeting => $"{Running} of {Total} server{(Total == 1 ? "" : "s")} running";

    static readonly Lazy<int> TotalMB = new(() => SystemMemory.Current().TotalMB);
    int UsedMB => _main.Servers.Where(s => s.IsRunning).Sum(s => (int)s.Record.RamMB);
    /// <summary>What the running servers may use together, out of what this computer has.</summary>
    public string UsedGb => RamAdvisor.Gb(UsedMB)[..^3];
    public string OfTotalGb => "of " + RamAdvisor.Gb(TotalMB.Value);
    public double UsedShare => Math.Min(1, UsedMB / (double)Math.Max(1, TotalMB.Value));

    IEnumerable<ServerItemViewModel> Crashed => _main.Servers.Where(s => s.Status == ServerStatus.Crashed);
    public bool HasCrashed => Crashed.Any();
    public string CrashTitle => Crashed.ToList() is { Count: > 0 } c ? c.Count == 1 ? $"{c[0].Name} crashed" : $"{c.Count} servers crashed" : "";
    public string CrashMessage => Crashed.Count() == 1 ? "It stopped by itself. The last lines of its console say why." : "They stopped by themselves. The last lines of each console say why.";

    // ---- several servers at once -------------------------------------------------------------
    IReadOnlyList<ServerItemViewModel> Ticked => Several ? [.. _main.Servers.Where(s => s.Ticked)] : [];
    string _tickedText = "";
    /// <summary>"2 selected". Keeps the last number while the bar slides away.</summary>
    public string TickedText { get => _tickedText; private set => Set(ref _tickedText, value); }
    /// <summary>What the bar shows, and nothing while no box is ticked.</summary>
    public OverviewViewModel? Bar => Ticked.Count > 0 ? this : null;
    bool _working, _clearing;

    /// <summary>One job for several servers. While one is being done the others wait.</summary>
    AsyncCommand Job(ServerJob job, Func<IReadOnlyList<ServerItemViewModel>> servers, bool all = false) => new(async () =>
    {
        _working = true; RaiseJobs();
        try { if (await ServerActions.RunAsync(job, [.. servers()]) && job != ServerJob.BackUp && !all) ClearTicks(); }
        finally { _working = false; RaiseJobs(); }
    }, () => !_working && servers().Any(s => job.Fits(s.Status)));

    void RaiseJobs() { foreach (var c in new[] { StartAllCommand, StopAllCommand, StartTickedCommand, StopTickedCommand, BackUpTickedCommand }) c.RaiseCanExecuteChanged(); }

    public void ClearTicks()
    {
        _clearing = true;           // all at once: the bar must not count down while it slides away
        foreach (var s in _main.Servers) s.Ticked = false;
        _clearing = false;
        TicksChanged();
    }

    public void TicksChanged()
    {
        if (_clearing) return;
        if (Ticked.Count > 0) TickedText = $"{Ticked.Count} selected";
        Raise(nameof(Bar)); RaiseJobs();
    }

    // ---- one-click server ------------------------------------------------------------------
    bool _quickBusy; string _quickMessage = "", _quickError = "";
    public bool QuickBusy { get => _quickBusy; private set { if (Set(ref _quickBusy, value)) { Raise(nameof(QuickIdle)); Raise(nameof(QuickWord)); QuickCreateCommand.RaiseCanExecuteChanged(); } } }
    public bool QuickIdle => !QuickBusy;
    public string QuickMessage { get => _quickMessage; private set => Set(ref _quickMessage, value); }
    public string QuickError { get => _quickError; private set { if (Set(ref _quickError, value)) Raise(nameof(HasQuickError)); } }
    public bool HasQuickError => QuickError.Length > 0;
    public string QuickWord => QuickBusy ? "Creating…" : "Create my server";
    public AsyncCommand QuickCreateCommand { get; }
    public RelayCommand BrowseCommand { get; }

    /// <summary>For pictures: the card while it works, or after it failed.</summary>
    public void PretendQuick(string? message, string? error) { QuickMessage = message ?? ""; QuickError = error ?? ""; QuickBusy = message is not null; }

    /// <summary>Makes the server. Replaced in tests.</summary>
    public Func<bool, IProgress<ProvisionProgress>, Task<ServerRecord>> QuickMake { get; set; } = async (eula, progress) =>
        (await QuickServer.CreateAsync(AppServices.Store, AppServices.Settings.DefaultJava, AppPaths.DefaultServersDir, eula, progress)).Item1;

    bool _quickEula, _quickRefused;
    /// <summary>Never ticked by the app. Without it nothing is created.</summary>
    public bool QuickEula { get => _quickEula; set { if (Set(ref _quickEula, value)) { Raise(nameof(QuickTip)); QuickCreateCommand.RaiseCanExecuteChanged(); } } }
    public string? QuickTip => QuickEula ? null : "Accept the EULA first";
    public bool QuickRefused { get => _quickRefused; private set => Set(ref _quickRefused, value); }
    public static string RefusedText => CreatePermission.Refused;

    async Task QuickCreateAsync()
    {
        QuickError = ""; QuickRefused = false;
        if (!await CreateWizardViewModel.AskDownloadAsync(java: true)) { QuickRefused = true; return; }
        QuickBusy = true; QuickMessage = "Getting ready…";
        try
        {
            var progress = new Progress<ProvisionProgress>(p => QuickMessage = p.Line);
            var rec = await QuickMake(QuickEula, progress);
            QuickEula = false;
            ToastService.Shared.Show($"{rec.Name} is ready", "Press Start to launch it.", "check-circle", "ok");
            _main.Open(rec.Id);
        }
        catch (Exception e) { QuickError = e.Message; }
        finally { QuickBusy = false; }
    }

    public RelayCommand OpenCommand { get; }
    public RelayCommand SeeCrashCommand { get; }
    public AsyncCommand StartAllCommand { get; }
    public AsyncCommand StopAllCommand { get; }
    public AsyncCommand StartTickedCommand { get; }
    public AsyncCommand StopTickedCommand { get; }
    public AsyncCommand BackUpTickedCommand { get; }
    public RelayCommand ClearTicksCommand { get; }
    public AsyncCommand PlayMinecraftCommand => _main.PlayMinecraftCommand;

    public void Refresh()
    {
        foreach (var p in new[] { nameof(Servers), nameof(HasServers), nameof(Empty), nameof(Several), nameof(Total), nameof(Running), nameof(PlayersOnline),
                                  nameof(UsedGb), nameof(UsedShare), nameof(Greeting), nameof(HasCrashed), nameof(CrashTitle), nameof(CrashMessage) }) Raise(p);
        if (Several) TicksChanged(); else ClearTicks();     // one server alone has no box, so nothing could take its tick away
    }
}
