using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core.Adapters;
using CraftPanel.Core.Runtime;

namespace CraftPanel.Tests;

/// <summary>Pictures of the sidebar and the Overview with the same servers, in the same states, as <c>ZZHomePictures</c> of the Mac app draws them.</summary>
public class HomePictures
{
    /// <summary>One runs with a player, one is off, one crashed; further ones are off.</summary>
    public static TempDir Home(int count)
    {
        var t = Shot.Seed(count > 0, count);
        ToastService.Shared.Clear();
        var all = AppServices.Store.All;
        if (count > 0)
        {
            var rt = AppServices.Processes.Runtime(all[0].Id);
            rt.Push(LogStream.Stdout, "[12:00:01] [Server thread/INFO]: Steve joined the game");
            rt.ForceStateForTest(ServerStatus.Running, startedAt: DateTime.Now.AddSeconds(-4320));
            AppServices.Metrics.Inject(all[0].Id, [new(DateTime.UtcNow, 410, 62)]);
        }
        if (count > 2) AppServices.Processes.Runtime(all[2].Id).ForceStateForTest(ServerStatus.Crashed);
        return t;
    }

    static void Window(string name, int count = 3, double w = 1180, double h = 780, Action<MainViewModel>? act = null)
    {
        using var t = Home(count);
        var window = new MainWindow { Width = w, Height = h };
        var main = (MainViewModel)window.DataContext!;
        act?.Invoke(main);
        window.Show(); Shot.Settle(500);
        Shot.Save(window, name);
        window.Close();
    }

    [AvaloniaFact]
    public void Pictures()
    {
        Palette.Dark.Apply(Application.Current!);
        Window("home-dark");
        Window("home-empty", 0);
        Window("home-one", 1);
        Window("home-small", w: 900, h: 600);
        foreach (var count in new[] { 2, 4, 5 }) Window($"home-{count}", count);
        Window("home-ticked", act: m => { m.Servers[0].Ticked = true; m.Servers[1].Ticked = true; });
        Window("home-rail", act: m => m.SidebarCollapsed = true);
        Window("home-server", act: m => m.Open(m.Servers[1].Id));
        Window("home-rail-server", act: m => { m.SidebarCollapsed = true; m.Open(m.Servers[1].Id); });
        foreach (var theme in new[] { "dark", "light" })
        {
            Palette.Make(theme).Apply(Application.Current!);
            if (theme == "light") Window("home-light");
            Window($"welcome-busy-{theme}", 0, act: m => m.Overview.PretendQuick("Downloading Minecraft 26.2…", null));
            Window($"welcome-error-{theme}", 0, act: m => m.Overview.PretendQuick(null, "No internet connection. Check it and try again."));
            // each state on a card and a row
            using var t = Shot.Seed(count: 5);
            ToastService.Shared.Clear();
            var states = new[] { ServerStatus.Running, ServerStatus.Starting, ServerStatus.Stopping, ServerStatus.Crashed, ServerStatus.Stopped };
            for (var i = 0; i < 5; i++) AppServices.Processes.Runtime(AppServices.Store.All[i].Id).ForceStateForTest(states[i], startedAt: DateTime.Now.AddSeconds(-4320));
            var w = new MainWindow { Width = 1180, Height = 860 }; w.Show(); Shot.Settle(500);
            Shot.Save(w, $"home-states-{theme}"); w.Close();
        }
        Palette.Dark.Apply(Application.Current!);
    }
}
