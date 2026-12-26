namespace CraftPanel.Core.Network;

/// <summary>
/// The rules for opening a server to the internet, as plain functions so every case can be tested. They match the pressed
/// button's rules in the Mac app's <c>TunnelPermission.swift</c> (docs/design.md, section 9). The Mac also opens tunnels by
/// itself and has rules for that; this app only opens one when someone presses the button.
/// </summary>
public static class PermissionRules
{
    public enum Reply { Allow, Once, Deny }
    public enum Step { Go, Ask, Stay }

    /// <summary>After this many "Don't allow" the app stops asking until the answer is changed in Settings.</summary>
    public const int RefusalsBeforeSilence = 2;

    /// <param name="Allowed">true = always allowed, false = refused for good, null = no answer yet.</param>
    public readonly record struct State(bool? Allowed = null, int Refusals = 0);

    /// <summary>Someone pressed "Start tunnel".</summary>
    public static Step WhenPressed(State s, bool once) => once || s.Allowed == true ? Step.Go : s.Allowed == false ? Step.Stay : Step.Ask;

    public static State After(Reply reply, State s) => reply switch
    {
        Reply.Allow => new(true),
        Reply.Once => s,
        _ => new(s.Refusals + 1 >= RefusalsBeforeSilence ? false : s.Allowed, s.Refusals + 1),
    };

    /// <summary>The switch in Settings. On is a yes. Off forgets the answer, so the button asks again.</summary>
    public static State AfterSwitch(bool on) => new(on ? true : null);

    // ---- words (the same as on the Mac) ---------------------------------------------------------

    public static string Title(string server) => $"Open {server} to the internet?";
    public const string Message = "Friends anywhere can then join with a link. It goes through bore.pub, a free public service. “Allow” counts for all your Java servers. You can change it in Settings, Privacy.";
    public const string Blocked = "You said no to opening servers to the internet, so OMNIServers has stopped asking.";

    /// <summary>One line in Settings that says where things stand.</summary>
    public static string Status(State s) => s.Allowed switch
    {
        false => "You said no twice, so OMNIServers has stopped asking. Switch this on to allow it.",
        true => "You allowed this for all your Java servers.",
        null => "OMNIServers asks before the first one opens.",
    };
}
