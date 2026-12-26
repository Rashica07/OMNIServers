using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core;
using CraftPanel.Core.Addons;

namespace CraftPanel.Tests;

/// <summary>Pictures of the "New server" window in every step and state, from the same made-up lists and under the same names as <c>ZZCreatePictures</c> of the Mac app draws them.</summary>
public class CreatePictures
{
    static readonly List<VersionInfo> Versions = [.. new[] { "26.4.1", "26.4", "26.3", "26.2", "26.1.2", "26.1.1", "1.21.11", "1.21.10", "1.21.9", "1.21.8", "1.21.7", "1.21.6" }.Select(v => new VersionInfo(v, "release")), new("26.4-rc-2", "snapshot")];
    static readonly List<ModpackHit> Packs = [.. new[]
    {
        ("Cobblemon Official", "The official modpack of the Cobblemon mod, for Fabric."), ("Fabulously Optimized", "Beautiful graphics, speedy performance and familiar features in a simple package. 1.21.11!"),
        ("Better MC", "The best vanilla+ pack: new bosses, new dimensions, structures, gear and much more to find in one large world that never seems to end."),
        ("Prominence II", "An RPG with quests, classes and talents."), ("Simply Optimized", "Only what makes the game faster."), ("Adrenaline", "Fast and light."),
    }.Select((p, i) => new ModpackHit("p" + i, p.Item1, p.Item2, null, 1000))];

    static CreateWizardViewModel.Outside Outside(Func<IProgress<ProvisionProgress>, Task>? make = null, bool broken = false) => new()
    {
        Versions = (_, _) => broken ? throw new HttpRequestException("The Internet connection appears to be offline.") : Task.FromResult(Versions),
        Packs = (_, _) => Task.FromResult(Packs),
        Make = async (_, p, ct) => { if (make is not null) await make(p); await Task.Delay(-1, ct); throw new OperationCanceledException(); },
        Memory = () => new SystemMemory(16384, 9000, null, "M1", 8), Mac = true,
        Folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Documents", "CraftPanel Servers"),
    };

    static CreateWizardViewModel At(string choice, int steps = 0, CreateWizardViewModel.Outside? outside = null)
    {
        var m = new CreateWizardViewModel(WizardMode.Custom, outside ?? Outside()) { Choice = choice };
        for (var i = 0; i < steps; i++) m.NextCommand.Execute(null);
        return m;
    }

    static void Shoot(string name, CreateWizardViewModel m, double w = 700, double h = 720)
    {
        var window = new CreateWizardWindow(m) { Width = w, Height = h };
        window.Show(); Shot.Settle(450);
        Shot.Save(window, name); window.Hide();
    }

    [AvaloniaFact]
    public void Pictures()
    {
        using var t = Shot.Seed(withServers: false);
        AppServices.Settings.CreateAllowed = true;
        Dialogs.Current = new FakeDialogs();
        foreach (var look in new[] { "dark", "light" })
        {
            Palette.Make(look).Apply(Application.Current!);
            Shoot($"create-type-{look}", At("paper"));
            Shoot($"create-type-fabric-{look}", At("fabric"));
            Shoot($"create-type-small-{look}", At("omnihost"), 560, 520);
            var version = At("paper", 1);
            Shoot($"create-version-{look}", version);
            version.VersionQuery = "zz";
            Shoot($"create-version-none-{look}", version);
            Shoot($"create-version-error-{look}", At("paper", 1, Outside(broken: true)));
            var mode = At("gamemode", 1); mode.Mode = CreateFlow.GameModes[1];
            Shoot($"create-mode-{look}", mode);
            var pack = At("modpack", 1); pack.Pack = pack.Packs[1];
            Shoot($"create-pack-{look}", pack);
            var setup = At("paper", 2);
            Shoot($"create-setup-{look}", setup);
            Shoot($"create-setup-small-{look}", setup, 560, 520);
            setup.EulaAccepted = true;
            Shoot($"create-setup-ticked-{look}", setup, 700, 1250);
            Shoot($"create-setup-omnihost-{look}", At("omnihost", 1));
            var failed = At("paper", 2, Outside(_ => throw new ProvisionException("The internet connection was lost while Minecraft was downloading."))); failed.EulaAccepted = true;
            _ = failed.MakeAsync();
            Shoot($"create-failed-{look}", failed);
            var working = At("paper", 2, Outside(p => { p.Report(new("d", "Downloading Paper 26.4.1…", 42)); return Task.CompletedTask; })); working.EulaAccepted = true;
            _ = working.MakeAsync();
            Shoot($"create-working-{look}", working); working.Cancel();
            var q = DialogService.DownloadQuestion(java: true); q.Show(); Shot.Settle(300);
            Shot.Save(q, $"create-download-{look}"); q.Close();
            ToastService.Shared.Clear();       // other tests leave some behind
            var main = new MainWindow { Width = 1180, Height = 860 };
            main.Show(); Shot.Settle(500);
            Shot.Save(main, $"welcome-{look}"); main.Close();
        }
        Palette.Dark.Apply(Application.Current!);
    }
}
