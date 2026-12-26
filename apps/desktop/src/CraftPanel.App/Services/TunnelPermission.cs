using CraftPanel.Core.Network;

namespace CraftPanel.App.Services;

/// <summary>
/// Asks before a server is opened to the internet, and remembers the answer in the settings file. This is the app's own
/// promise, not a lock in Windows or Linux.
/// </summary>
public sealed class TunnelPermission
{
    public static TunnelPermission Shared { get; } = new();

    /// <summary>Servers that may be open until they stop ("Only this time").</summary>
    readonly HashSet<Guid> _once = [];

    /// <summary>Closes a server's tunnel. Replaced in tests.</summary>
    public Action<Guid> Close { get; set; } = id => TunnelManager.Shared.Stop(id);

    public PermissionRules.State State => new(AppServices.Settings.TunnelAllowed, AppServices.Settings.TunnelRefusals);
    public string Status => PermissionRules.Status(State);
    /// <summary>There is an answer to forget.</summary>
    public bool HasAnswer => State != default;

    PermissionRules.Step Step(Guid id) { lock (_once) return PermissionRules.WhenPressed(State, _once.Contains(id)); }

    /// <summary>The button can't do anything: refused twice, so only Settings can change it.</summary>
    public bool Blocked(Guid id) => Step(id) == PermissionRules.Step.Stay;

    /// <summary>Someone pressed "Start tunnel": true when it may open, after asking if there is no answer yet.</summary>
    public async Task<bool> MayOpenAsync(Guid id, string server)
    {
        if (Step(id) is var step && step != PermissionRules.Step.Ask) return step == PermissionRules.Step.Go;
        var reply = await Dialogs.Current.AskTunnelAsync(server);
        if (reply == PermissionRules.Reply.Once) lock (_once) _once.Add(id);
        Save(PermissionRules.After(reply, State));
        return reply != PermissionRules.Reply.Deny;
    }

    /// <summary>The switch in Settings.</summary>
    public void Set(bool on) => Save(PermissionRules.AfterSwitch(on));
    /// <summary>"Ask me again" in Settings: as if nothing was ever answered.</summary>
    public void Forget() => Save(default);

    /// <summary>Someone pressed Stop on the tunnel: "only this time" is used up, so the next start asks again.</summary>
    public void StoppedByHand(Guid id) { lock (_once) _once.Remove(id); }

    /// <summary>The server stopped (called from any thread), so "only this time" ends here.</summary>
    public void ServerStopped(Guid id)
    {
        bool was;
        lock (_once) was = _once.Remove(id);
        if (was) Close(id);
    }

    static void Save(PermissionRules.State s)
    {
        AppServices.Settings.TunnelAllowed = s.Allowed; AppServices.Settings.TunnelRefusals = s.Refusals;
        AppServices.Settings.Save();
    }
}
