using Avalonia;
using Avalonia.Headless;
using CraftPanel.App;
using CraftPanel.Tests;

[assembly: AvaloniaTestApplication(typeof(TestAppBuilder))]
// Several tests point the app's data folder somewhere temporary (a global); run them one at a time.
[assembly: Xunit.CollectionBehavior(DisableTestParallelization = true)]

namespace CraftPanel.Tests;

public static class TestAppBuilder
{
    public static AppBuilder BuildAvaloniaApp()
    {
        // Never touch the real user data folder from tests.
        CraftPanel.Core.AppPaths.DataOverride ??= Path.Combine(Path.GetTempPath(), "cp-tests-data-" + Environment.ProcessId);
        // The Add-ons page searches Modrinth as it opens: no test goes on the internet for that.
        CraftPanel.App.ViewModels.AddonsViewModel.Search = (_, _, _, _, _, _, _, _) => Task.FromResult(new CraftPanel.Core.Addons.ModrinthSearchResult([], 0));
        // the same for the health check in Settings, which asks Mojang and others whether they answer
        CraftPanel.App.ViewModels.AppSettingsViewModel.RunDoctor = _ => Task.FromResult<List<CraftPanel.Core.DoctorCheck>>(
        [
            new("Java", CraftPanel.Core.CheckLevel.Ok, "Java 21 found."),
            new("Free disk space", CraftPanel.Core.CheckLevel.Warn, "Only a little room is left on the disk your servers are on, so a backup of a big world may not fit."),
        ]);
        return AppBuilder.Configure<CraftPanel.App.App>().UseSkia().UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false });
    }
}
