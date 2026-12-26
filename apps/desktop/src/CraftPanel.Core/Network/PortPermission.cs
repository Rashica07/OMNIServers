namespace CraftPanel.Core.Network;

/// <summary>
/// "Open port N on your router?" (docs/design.md, section 9): asked the first time the button is pressed, never by the app on
/// its own. A yes is remembered for that port. A no is not counted, because nothing happens without pressing again.
/// The same words and rule as <c>PageAsk.routerPort</c> in the Mac app.
/// </summary>
public static class PortPermission
{
    public static string Title(int port) => $"Open port {port} on your router?";
    public const string Message = "OMNIServers asks your router to send that port to this computer, so friends anywhere can reach the server.";

    public static bool Allowed(AppSettings settings, int port) => settings.RouterPortsAllowed.Contains(port);

    public static void Allow(AppSettings settings, int port)
    {
        if (Allowed(settings, port)) return;
        settings.RouterPortsAllowed.Add(port);
        settings.Save();
    }
}
