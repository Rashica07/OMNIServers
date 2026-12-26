using System.Collections.ObjectModel;
using CraftPanel.App.Services;
using CraftPanel.Core;
using CraftPanel.Core.Network;
using CraftPanel.Core.Adapters;
using CraftPanel.Core.Runtime;

namespace CraftPanel.App.ViewModels;

public enum ServerSection { Performance, Console, Chat, Network, Players, Map, Settings, Addons, Mods, Worlds, Backups, Files }

public static class ServerSectionExt
{
    public static string Label(this ServerSection s) => s == ServerSection.Addons ? "Add-ons" : s.ToString();

    public static string Icon(this ServerSection s) => s switch
    {
        ServerSection.Performance => "activity", ServerSection.Console => "terminal", ServerSection.Chat => "message-circle", ServerSection.Network => "signal", ServerSection.Players => "users",
        ServerSection.Map => "map", ServerSection.Settings => "sliders", ServerSection.Addons => "sparkle", ServerSection.Mods => "package",
        ServerSection.Worlds => "globe", ServerSection.Backups => "archive", _ => "folder",
    };

    /// <summary>Bedrock has no RCON, no Modrinth ecosystem and a different world format; Mods only shows for loaders that load a mods/ folder.</summary>
    public static bool AppliesTo(this ServerSection s, ServerType t)
    {
        if (s == ServerSection.Mods) return t.UsesModsFolder();
        if (s == ServerSection.Map) return BlueMapSupported(t);
        if (!t.IsBedrock() && !t.IsOmniHost()) return true;   // OMNIHost: no Minecraft-console features (players tab, chat, worlds, addons)
        return s is not (ServerSection.Players or ServerSection.Addons or ServerSection.Worlds or ServerSection.Chat);
    }

    static bool BlueMapSupported(ServerType t) => Core.Addons.BlueMap.Supported(t);
}

public sealed class SectionTab(ServerSection section, Action<ServerSection> select) : ViewModelBase
{
    bool _active;
    public ServerSection Section { get; } = section;
    public string Label => Section.Label();
    public string Icon => Section.Icon();
    public bool IsActive { get => _active; set => Set(ref _active, value); }
    public RelayCommand SelectCommand { get; } = new(() => select(section));
}

/// <summary>One server's page: header (name, status, start/stop) and the tab strip with the active section's view-model.</summary>
public sealed class ServerDetailViewModel : ViewModelBase, IDisposable
{
    readonly MainViewModel _main;
    ViewModelBase? _section;
    readonly System.ComponentModel.PropertyChangedEventHandler _onServer;
    ServerSection _current = ServerSection.Console;

    public ServerItemViewModel Server { get; }
    public ObservableCollection<SectionTab> Tabs { get; } = [];

    /// <summary>OMNIServers settings, Privacy: where an answer about the internet can be changed.</summary>
    public void OpenSettings() => _main.RunHelpAction(new("", Core.Help.HelpActionKind.SettingsTab, nameof(SettingsTab.Privacy)));

    public ServerDetailViewModel(ServerItemViewModel server, MainViewModel main)
    {
        Server = server; _main = main;
        foreach (var s in Enum.GetValues<ServerSection>().Where(s => s.AppliesTo(server.Record.ServerType)))
            Tabs.Add(new SectionTab(s, Select));
        PowerCommand = new AsyncCommand(async () =>
        {
            if (Power.Primary) await Starter(Server); else Stopper(Server);
        }, () => !Power.Busy);
        StartCommand = new AsyncCommand(() => ServerActions.StartAsync(Server), () => Server.CanStart);
        StopCommand = new RelayCommand(() => ServerActions.Stop(Server), () => Server.CanStop);
        RestartCommand = new AsyncCommand(RestartAsync, () => Server.IsRunning);
        KillCommand = new RelayCommand(() => Server.Runtime.Kill(), () => Server.IsRunning);
        OpenFolderCommand = new RelayCommand(() => Dialogs.Current.OpenFolder(Server.Record.Path));
        CopyAddressCommand = new RelayCommand(() => { Dialogs.Current.CopyText(Address); ToastService.Shared.Show("Address copied", Address, "copy", "ok"); });
        JoinCommand = new AsyncCommand(async () =>
        {
            // Java servers: hand over to OMNI Launcher, which opens straight onto the server.
            if (!Server.Record.ServerType.IsBedrock() && !string.IsNullOrWhiteSpace(Server.Record.McVersion))
                await UpdateFlow.EnsureLauncherAsync();   // not installed: offers to download it; installed: offers a newer build once
            if (!Server.Record.ServerType.IsBedrock() && OmniLauncherLink.CanPlay(Server.Record.McVersion))
            {
                var pub = TunnelManager.Shared.Status(Server.Record.Id) is { Running: true, Address: { Length: > 0 } a } ? a : null;
                if (OmniLauncherLink.Play(Server.Record.Name, $"localhost:{ServerPort}", pub, Server.Record.McVersion!))
                {
                    ToastService.Shared.Show("Opening OMNI Launcher", "Pick an instance and press Play.", "play", "ok");
                    return;
                }
            }
            var plan = JoinLink.Plan(Server.Record.ServerType, Server.Record.Name, Address);
            if (!plan.Bedrock) Dialogs.Current.CopyText(plan.Address);
            var opened = JoinLink.Open(plan);
            ToastService.Shared.Show(plan.Bedrock ? (opened ? "Opening Minecraft" : "Couldn't open Minecraft") : "Address copied",
                plan.Bedrock ? "The server is added to your list: pick it and join." : (opened ? "Minecraft is opening. Choose Multiplayer, Add Server, and paste." : "Open Minecraft, choose Multiplayer, Add Server, and paste."),
                "play", opened || !plan.Bedrock ? "ok" : "warn", null, 5);
        });
        InviteCommand = new RelayCommand(() => { Dialogs.Current.CopyText(LaunchInfo.InviteText(Server.Record.Name, Address, Server.Record.McVersion)); ToastService.Shared.Show("Invite copied", "Paste it into a message to your friends.", "copy", "ok"); });
        ChangeVersionCommand = new AsyncCommand(() => Dialogs.Current.ShowChangeVersionAsync(Server.Record), () => !Server.IsRunning && !Server.Record.ServerType.IsBedrock());
        _onServer = (_, e) =>
        {
            if (e.PropertyName is nameof(ServerItemViewModel.IsRunning) or nameof(ServerItemViewModel.Status))
            {
                Relayout();
                PowerCommand.RaiseCanExecuteChanged();
                Raise(nameof(PowerWord)); Raise(nameof(PowerIcon)); Raise(nameof(HasPowerIcon)); Raise(nameof(PowerPrimary)); Raise(nameof(PowerBusy));
                Raise(nameof(Reattached)); Raise(nameof(Starting));
                StartCommand.RaiseCanExecuteChanged(); StopCommand.RaiseCanExecuteChanged(); RestartCommand.RaiseCanExecuteChanged();
                KillCommand.RaiseCanExecuteChanged(); ChangeVersionCommand.RaiseCanExecuteChanged();
                Raise(nameof(NeedsEula)); Raise(nameof(ShowLaunch)); Raise(nameof(LaunchSteps)); Raise(nameof(HasAddress));
            }
        };
        Server.PropertyChanged += _onServer;
        _layout = ServerPage.LayoutFor(_width, Server.IsRunning);
        Select(ServerSection.Console);
    }

    // ---- what fits, and the header's one big button (ServerPage in Core, the same rules as the Mac app)

    double _width = 900;
    ServerPage.Layout _layout = ServerPage.LayoutFor(900, false);
    /// <summary>The width of the content pane; the view reports it.</summary>
    public double Width { get => _width; set { _width = value; Relayout(); } }
    public bool RailNames => _layout.RailNames;
    public bool ShowPlayers => _layout.ShowPlayers;
    public double RailWidth => _layout.RailNames ? ServerPage.RailWide : ServerPage.RailNarrow;
    public bool Narrow => _width < 700;
    public double TitleSize => Narrow ? 24 : 32;
    public double TitleSpacing => TitleSize * -0.03;

    void Relayout()
    {
        _layout = ServerPage.LayoutFor(_width, Server.IsRunning);
        Raise(nameof(RailNames)); Raise(nameof(ShowPlayers)); Raise(nameof(RailWidth)); Raise(nameof(Narrow)); Raise(nameof(TitleSize)); Raise(nameof(TitleSpacing));
    }

    ServerPage.Power Power => ServerPage.PowerFor(Server.Status);
    public string PowerWord => Power.Word;
    public string? PowerIcon => Power.Icon;
    public bool HasPowerIcon => Power.Icon is not null;
    public bool PowerPrimary => Power.Primary;
    public bool PowerBusy => Power.Busy;
    public AsyncCommand PowerCommand { get; }
    /// <summary>What the big button does. Tests put their own here, so no real server is ever started by one.</summary>
    public Func<ServerItemViewModel, Task> Starter { get; set; } = ServerActions.StartAsync;
    public Action<ServerItemViewModel> Stopper { get; set; } = ServerActions.Stop;

    public string? VersionTag => Server.Record.McVersion is { Length: > 0 } v ? $"MC {v}" : null;
    public bool HasVersion => VersionTag is not null;
    public bool Reattached => Server.IsRunning && Server.Runtime.Reattached;
    public bool Starting => Server.Status == ServerStatus.Starting;
    public string ChangeVersionWord => "Change version or loader…";

    public ViewModelBase? Section { get => _section; private set => Set(ref _section, value); }
    public ServerSection Current => _current;

    public AsyncCommand StartCommand { get; }
    public RelayCommand StopCommand { get; }
    public AsyncCommand RestartCommand { get; }
    public RelayCommand KillCommand { get; }
    public RelayCommand OpenFolderCommand { get; }
    public AsyncCommand ChangeVersionCommand { get; }

    public RelayCommand CopyAddressCommand { get; }
    public RelayCommand InviteCommand { get; }
    public AsyncCommand JoinCommand { get; }

    /// <summary>The address friends on this network type into Minecraft (the Network tab has tunnel and public options).</summary>
    int ServerPort => LaunchInfo.Port(Server.Record);
    public string Address => LaunchInfo.Address(Net.LanIp(), ServerPort);
    public bool HasAddress => Server.IsRunning;

    public bool ShowLaunch => Server.Status is ServerStatus.Starting or ServerStatus.Running;
    public IReadOnlyList<LaunchStep> LaunchSteps => LaunchInfo.Steps(Server.Status);

    public bool NeedsEula => Server.Runtime.NeedsEula;

    public void Select(ServerSection s)
    {
        if (!s.AppliesTo(Server.Record.ServerType)) s = ServerSection.Console;
        _current = s;
        foreach (var t in Tabs) t.IsActive = t.Section == s;
        var old = _section;
        Section = SectionFactory.Create(s, Server, this);
        (old as IDisposable)?.Dispose();      // it listens to the server: a page left behind would go on working
        Raise(nameof(Current));
    }

    public void Dispose()
    {
        (_section as IDisposable)?.Dispose();
        Server.PropertyChanged -= _onServer;
    }

    async Task RestartAsync()
    {
        if (!Server.IsRunning) return;
        Server.Runtime.Stop();
        for (var i = 0; i < 120 && Server.IsRunning; i++) await Task.Delay(500);
        await ServerActions.StartAsync(Server);
    }
}
