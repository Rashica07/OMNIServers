using CraftPanel.App.Services;
using CraftPanel.Core;
using CraftPanel.Core.Adapters;
using CraftPanel.Core.Performance;
using CraftPanel.Core.Runtime;

namespace CraftPanel.App.ViewModels;

/// <summary>A server as the sidebar, overview and header see it: the saved record plus its live runtime state.</summary>
public sealed class ServerItemViewModel : ViewModelBase
{
    public ServerRecord Record { get; }
    public ServerRuntime Runtime { get; }

    public ServerItemViewModel(ServerRecord record)
    {
        Record = record;
        Runtime = AppServices.Processes.Runtime(record.Id);
        StartCommand = new AsyncCommand(() => ServerActions.StartAsync(this), () => CanStart);
        StopCommand = new RelayCommand(() => ServerActions.Stop(this), () => CanStop);
        Runtime.StateChanged += () => { _ = ReadLimitsAsync(); Ui.Post(Refresh); };
        Runtime.PlayersChanged += () => Ui.Post(Refresh);
        AppServices.Metrics.Sampled += () => Ui.Post(() => { Raise(nameof(RamUsedText)); Raise(nameof(RamNow)); Raise(nameof(CpuText)); Raise(nameof(HasMetrics)); Raise(nameof(Uptime)); });
        _ = ReadLimitsAsync();
    }

    public AsyncCommand StartCommand { get; }
    public RelayCommand StopCommand { get; }

    public Guid Id => Record.Id;
    public string Name => Record.Name;
    public string Initial => Name.Length > 0 ? Name[..1].ToUpperInvariant() : "?";
    public string TypeLabel => Record.ServerType.Label();
    public string Subtitle => Record.McVersion is { Length: > 0 } v ? $"{TypeLabel} · {v}" : TypeLabel;
    public bool IsRunning => Runtime.IsRunning;
    public ServerStatus Status => Runtime.Status;
    public int OnlineCount => Runtime.Online().Count;
    public bool HasOnline => IsRunning && OnlineCount > 0;
    /// <summary>Who is on, as rows of the server page's list: large corners at both ends, small where rows touch.</summary>
    public IReadOnlyList<OnlinePlayer> OnlineRows
    {
        get
        {
            var names = IsRunning ? Runtime.Online() : [];
            return names.Select((n, i) => new OnlinePlayer(n, new(i == 0 ? 20 : 6, i == 0 ? 20 : 6, i == names.Count - 1 ? 20 : 6, i == names.Count - 1 ? 20 : 6))).ToList();
        }
    }
    public bool NoOneOnline => OnlineCount == 0;
    public string OnlineText => !IsRunning ? "" : OnlineCount == 0 ? "No one online" : OnlineCount == 1 ? "1 online" : $"{OnlineCount} online";

    public string StatusText => Status switch
    {
        ServerStatus.Starting => "Starting", ServerStatus.Running => Runtime.Reattached ? "Running (reattached)" : "Running", ServerStatus.Stopping => "Stopping",
        ServerStatus.Crashed => "Crashed", _ => "Stopped",
    };

    /// <summary>ok / warn / bad / idle — drives the status dot and badge colour.</summary>
    public string Tone => Status switch
    {
        ServerStatus.Running => "ok", ServerStatus.Starting or ServerStatus.Stopping => "warn", ServerStatus.Crashed => "bad", _ => "idle",
    };

    /// <summary>The state as one word, for the sidebar and the card.</summary>
    public string Word => Status.ToString();
    /// <summary>The sidebar says nothing about a server that is simply off.</summary>
    public bool ShowsWord => Status is not (ServerStatus.Stopped or ServerStatus.Unknown);
    public bool IsLive => Status == ServerStatus.Running;
    public bool Stopping => Status == ServerStatus.Stopping;
    public string OpenWord => Status == ServerStatus.Crashed ? "See why" : "Open";
    public string Details => $"{Subtitle} · {MemoryText}";
    public string Players => _limits.Players is { } most ? $"{OnlineCount}/{most}" : $"{OnlineCount}";
    public string SpokenPlayers => _limits.Players is { } most ? $"{OnlineCount} of {most} players online" : $"{OnlineCount} player{(OnlineCount == 1 ? "" : "s")} online";
    /// <summary>Everything a row shows, as one sentence: for screen readers, and the tooltip of the icon sidebar.</summary>
    public string Spoken => string.Join(", ", new[] { Name, Subtitle, Word, IsLive ? SpokenPlayers : null }.OfType<string>());
    public string Tip => IsLive ? SpokenPlayers : Name;
    /// <summary>What friends on this network type into Minecraft.</summary>
    public string Address => LaunchInfo.Address(_limits.LanIp, _limits.Port);
    public string Uptime => IsRunning ? PerformanceChart.Uptime(Runtime.StartedAt, DateTime.Now) : "—";

    bool _ticked;
    /// <summary>Chosen on the Overview, to do something to several servers at once.</summary>
    public bool Ticked { get => _ticked; set => Set(ref _ticked, value); }

    /// <summary>The numbers that stand in the server's own settings file, and this computer's address.</summary>
    public sealed record Limits(int Port, int? Players, string? LanIp)
    {
        public static Limits Read(ServerRecord r)
        {
            var port = GameServers.DefaultPort(r.ServerType); int? players = null;
            try
            {
                port = LaunchInfo.Port(r);
                players = r.ServerType.IsOmniHost() ? PumpkinConfig.Read(r.Path)?.MaxPlayers
                    : !r.ServerType.IsGame() && int.TryParse(Properties.Load(r.Path).Get("max-players"), out var most) ? most : null;
            }
            catch { }       // a folder that can't be read shows the usual numbers
            return new(port, players, Net.LanIp());
        }
    }

    Limits _limits = new(25565, null, null);

    /// <summary>Read when the app opens and when the state changes, away from the window: the folder may be on a slow network drive.</summary>
    async Task ReadLimitsAsync()
    {
        var read = await Task.Run(() => Limits.Read(Record));
        Ui.Post(() => { if (_limits == read) return; _limits = read; Refresh(); });
    }

    public bool HasMetrics => IsRunning && AppServices.Metrics.Latest(Id) is not null;
    public string RamUsedText => AppServices.Metrics.Latest(Id) is { } m && IsRunning ? $"{RamAdvisor.Gb(m.RamMB)} / {RamAdvisor.Gb((int)Record.RamMB)}" : MemoryText;
    public string RamNow => AppServices.Metrics.Latest(Id) is { } m && IsRunning ? RamAdvisor.Gb(m.RamMB) : "—";
    public string CpuText => AppServices.Metrics.Latest(Id) is { } m && IsRunning ? $"{m.CpuPct:0}%" : "—";
    public string MemoryText => RamAdvisor.Gb((int)Record.RamMB);

    public void Refresh()
    {
        Raise(nameof(Name)); Raise(nameof(Subtitle)); Raise(nameof(IsRunning)); Raise(nameof(Status)); Raise(nameof(StatusText)); Raise(nameof(Tone));
        Raise(nameof(OnlineCount)); Raise(nameof(OnlineRows)); Raise(nameof(NoOneOnline)); Raise(nameof(HasOnline)); Raise(nameof(OnlineText)); Raise(nameof(MemoryText)); Raise(nameof(CanStart)); Raise(nameof(CanStop));
        Raise(nameof(Word)); Raise(nameof(ShowsWord)); Raise(nameof(IsLive)); Raise(nameof(Stopping)); Raise(nameof(OpenWord)); Raise(nameof(Details));
        Raise(nameof(Players)); Raise(nameof(Spoken)); Raise(nameof(Tip)); Raise(nameof(Address)); Raise(nameof(Uptime)); Raise(nameof(RamNow)); Raise(nameof(CpuText));
        StartCommand.RaiseCanExecuteChanged(); StopCommand.RaiseCanExecuteChanged();
    }

    public bool CanMoveToOmniHost => OmniHostTransfer.CanTransfer(Record.ServerType);
    public bool CanStart => !IsRunning;
    public bool CanStop => IsRunning && Status != ServerStatus.Stopping;
}
