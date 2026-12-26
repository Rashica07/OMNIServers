using CraftPanel.App.ViewModels;
using CraftPanel.Core;
using CraftPanel.Core.Adapters;
using CraftPanel.Core.Backups;
using CraftPanel.Core.Runtime;
using CraftPanel.Core.Sharing;

namespace CraftPanel.App.Services;

/// <summary>What can be done to several servers at once.</summary>
public enum ServerJob { Start, Stop, BackUp }

/// <summary>
/// Starting, stopping and backing up, from the sidebar, the Overview and the server's own page. One place, so every button
/// says when it didn't work, and asks the same questions. The same as <c>ServerActions</c> in the Mac app.
/// </summary>
public static class ServerActions
{
    /// <summary>Whether it makes sense for a server in this state.</summary>
    public static bool Fits(this ServerJob job, ServerStatus s) => job switch
    {
        ServerJob.Start => s is ServerStatus.Stopped or ServerStatus.Crashed or ServerStatus.Unknown,
        ServerJob.Stop => s is ServerStatus.Starting or ServerStatus.Running,
        _ => true,
    };

    /// <summary>Starts one server: offers Java when it is missing, and asks first when another computer is running a shared server.</summary>
    public static async Task StartAsync(ServerItemViewModel server)
    {
        var rec = server.Record;
        var problem = await JavaCheck.CheckAsync(rec);
        if (problem is not null && !await JavaCheck.OfferFixAsync(rec, problem)) return;
        try { Start(server); }
        catch (LeaseHeldException held)
        {
            if (!await Dialogs.Current.ConfirmAsync($"{server.Name} is in use on another computer", $"{held.Message}\n\nRunning it on two computers at once can damage the world.", "Start anyway", true, "alert")) return;
            try { Start(server, force: true); } catch (Exception e) { Failed(server, "start", e); }
        }
        catch (Exception e) { Failed(server, "start", e); }
    }

    static void Start(ServerItemViewModel server, bool force = false)
    {
        server.Runtime.Start(server.Record, forceShareLease: force);
        AppServices.Store.Update(server.Record);
    }

    public static void Stop(ServerItemViewModel server)
    {
        try { server.Runtime.Stop(); } catch (Exception e) { Failed(server, "stop", e); }
    }

    static void Failed(ServerItemViewModel server, string what, Exception e)
    {
        server.Runtime.Push(LogStream.System, e.Message);
        ToastService.Shared.Show($"Couldn't {what} {server.Name}", e.Message, "alert-octagon", "bad");
    }

    /// <summary>Does a job to every server it fits, and says once how it went. True when nothing failed. Never asks anything.</summary>
    public static async Task<bool> RunAsync(ServerJob job, IReadOnlyList<ServerItemViewModel> servers)
    {
        var done = 0; var failed = new List<string>();
        foreach (var server in servers.Where(s => job.Fits(s.Status)).ToList())
            try
            {
                switch (job)
                {
                    case ServerJob.Start:
                        if (await JavaCheck.CheckAsync(server.Record) is { } problem) throw new ProvisionException(problem.Message);
                        Start(server);
                        break;
                    case ServerJob.Stop: server.Runtime.Stop(); break;
                    case ServerJob.BackUp: await BackUpAsync(server); break;
                }
                done++;
            }
            catch (Exception e)
            {
                server.Runtime.Push(LogStream.System, e.Message);
                failed.Add($"{server.Name}: {e.Message}");
            }
        if (done + failed.Count == 0) return true;
        var (title, detail) = Summary(job, done, failed);
        if (failed.Count > 0) ToastService.Shared.Show(title, detail, "alert-octagon", "bad");
        else ToastService.Shared.Show(title, detail, job switch { ServerJob.Start => "play", ServerJob.Stop => "stop", _ => "archive" });
        return failed.Count == 0;
    }

    static async Task BackUpAsync(ServerItemViewModel server)
    {
        var paused = server.IsRunning && await server.Runtime.PauseSavesAsync();
        try
        {
            await Task.Run(() =>
            {
                BackupManager.BackupNow(server.Record.Path, "bulk", "manual");
                BackupManager.ApplyRetention(server.Record.Path, AppServices.Settings);
            });
        }
        finally { if (paused) server.Runtime.ResumeSaves(); }
    }

    public static (string Title, string Detail) Summary(ServerJob job, int done, IReadOnlyList<string> failed)
    {
        static string Servers(int n) => $"{n} server{(n == 1 ? "" : "s")}";
        if (failed.Count > 0)
        {
            var not = job switch { ServerJob.Start => "didn't start", ServerJob.Stop => "didn't stop", _ => failed.Count == 1 ? "wasn't backed up" : "weren't backed up" };
            return ($"{failed.Count} of {Servers(done + failed.Count)} {not}", string.Join("\n", failed));
        }
        return (job switch { ServerJob.Start => $"Starting {Servers(done)}", ServerJob.Stop => $"Stopping {Servers(done)}", _ => $"{Servers(done)} backed up" }, "");
    }

    /// <summary>Copies this Java server onto OMNIHost as a new server, in its window. The Java server is never touched.
    /// Returns the new server, or null.</summary>
    public static Task<Guid?> MoveToOmniHostAsync(ServerRecord server) => Dialogs.Current.ShowMoveToOmniHostAsync(server);
}
