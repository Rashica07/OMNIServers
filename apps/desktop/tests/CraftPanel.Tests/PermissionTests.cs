using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Input;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core;
using CraftPanel.Core.Network;
using Xunit;
using static CraftPanel.Core.Network.PermissionRules;

namespace CraftPanel.Tests;

/// <summary>Opening a server to the internet asks first. The Mac app has the same cases (<c>TunnelPermissionTests.swift</c>). Change both.</summary>
public class PermissionTests
{
    [Theory]
    [InlineData("never touched: ask", null, 0, false, Step.Ask)]
    [InlineData("allowed", true, 0, false, Step.Go)]
    [InlineData("refused once: ask again", null, 1, false, Step.Ask)]
    [InlineData("refused twice", false, 2, false, Step.Stay)]
    [InlineData("only this time", null, 0, true, Step.Go)]
    [InlineData("only this time, after one refusal", null, 1, true, Step.Go)]
    public void WhenTheButtonIsPressed(string what, bool? allowed, int refusals, bool once, Step expected) =>
        Assert.True(expected == WhenPressed(new(allowed, refusals), once), what);

    [Fact]
    public void Answers()
    {
        Assert.Equal(new State(true), After(Reply.Allow, new(null, 1)));
        Assert.Equal(new State(), After(Reply.Once, new()));            // only this time is not remembered
        var first = After(Reply.Deny, new());
        Assert.Equal(new State(null, 1), first);
        Assert.Equal(new State(false, 2), After(Reply.Deny, first));
        Assert.Equal(new State(true), AfterSwitch(true));
        Assert.Equal(new State(), AfterSwitch(false));                   // off forgets the answer, so the button asks
    }

    static (TunnelPermission, FakeDialogs, List<Guid> Closed) Fresh(params Reply[] replies)
    {
        var d = new FakeDialogs(); foreach (var r in replies) d.TunnelReplies.Enqueue(r);
        Dialogs.Current = d;
        var closed = new List<Guid>();
        return (new TunnelPermission { Close = closed.Add }, d, closed);
    }

    [AvaloniaFact]
    public async Task AllowIsRememberedForEveryServerAndAfterARestart()
    {
        using var t = Shot.Seed();
        var (p, d, _) = Fresh(Reply.Allow);
        Assert.True(await p.MayOpenAsync(Guid.NewGuid(), "A")); Assert.True(await p.MayOpenAsync(Guid.NewGuid(), "B"));
        Assert.Single(d.Asked);
        Assert.Contains("Open A to the internet?", d.Asked[0].Title); Assert.Contains("bore.pub", d.Asked[0].Message);
        Assert.True(AppSettings.Load(Path.Combine(t.Path, "settings.json")).TunnelAllowed);
    }

    [AvaloniaFact]
    public async Task TwoRefusalsStopTheAskingUntilSettingsChangesIt()
    {
        using var t = Shot.Seed();
        var (p, d, _) = Fresh(Reply.Deny, Reply.Deny);
        var id = Guid.NewGuid();
        Assert.False(await p.MayOpenAsync(id, "A")); Assert.False(p.Blocked(id));
        Assert.False(await p.MayOpenAsync(id, "A")); Assert.True(p.Blocked(id));
        Assert.False(await p.MayOpenAsync(id, "A")); Assert.Equal(2, d.Asked.Count);
        var saved = AppSettings.Load(Path.Combine(t.Path, "settings.json"));
        Assert.False(saved.TunnelAllowed); Assert.Equal(2, saved.TunnelRefusals);
        Assert.Contains("stopped asking", p.Status);
        p.Forget();
        Assert.False(p.Blocked(id)); Assert.False(p.HasAnswer);
        p.Set(true);
        Assert.True(await p.MayOpenAsync(id, "A")); Assert.Equal(2, d.Asked.Count);
    }

    [AvaloniaFact]
    public async Task OnlyThisTimeEndsWithTheServerOrWithStop()
    {
        using var t = Shot.Seed();
        var (p, d, closed) = Fresh(Reply.Once, Reply.Once, Reply.Deny);
        Guid a = Guid.NewGuid(), b = Guid.NewGuid();
        Assert.True(await p.MayOpenAsync(a, "A")); Assert.True(await p.MayOpenAsync(a, "A")); Assert.Single(d.Asked);
        p.ServerStopped(b); Assert.Empty(closed);                        // some other server
        p.ServerStopped(a); Assert.Equal([a], closed);                   // the tunnel goes down with its server
        Assert.True(await p.MayOpenAsync(a, "A")); Assert.Equal(2, d.Asked.Count);
        p.StoppedByHand(a);
        Assert.False(await p.MayOpenAsync(a, "A")); Assert.Equal(3, d.Asked.Count);
        Assert.False(p.HasAnswer && p.State.Allowed is not null);        // "once" was never written down
    }

    // ---- the window ---------------------------------------------------------------------------------

    static QuestionWindow Question()
    {
        Palette.Dark.Apply(Avalonia.Application.Current!);
        var w = DialogService.TunnelQuestion("Survival SMP"); w.Show();
        Avalonia.Threading.Dispatcher.UIThread.RunJobs();
        return w;
    }

    [AvaloniaFact]
    public void EnterEscAndTheCrossAllMeanNo()
    {
        foreach (var close in new Action<QuestionWindow>[] { w => w.KeyPressQwerty(PhysicalKey.Enter, RawInputModifiers.None), w => w.KeyPressQwerty(PhysicalKey.Escape, RawInputModifiers.None), w => w.Close() })
        {
            var w = Question();
            Assert.Equal(["Allow", "Only this time", "Don’t allow"], w.Buttons.Select(b => (string)b.Content!));
            Assert.True(w.Buttons[2].IsFocused);                         // so Enter can't open anything by accident
            close(w);
            Assert.False(w.IsVisible); Assert.Equal(2, w.Given);
        }
    }

    [AvaloniaFact]
    public void ArrowsMoveAndSpacePresses()
    {
        var w = Question();
        w.KeyPressQwerty(PhysicalKey.ArrowUp, RawInputModifiers.None); Assert.True(w.Buttons[1].IsFocused);
        w.KeyPressQwerty(PhysicalKey.ArrowUp, RawInputModifiers.None); Assert.True(w.Buttons[0].IsFocused);
        w.KeyPressQwerty(PhysicalKey.ArrowUp, RawInputModifiers.None); Assert.True(w.Buttons[2].IsFocused);
        w.KeyPressQwerty(PhysicalKey.ArrowDown, RawInputModifiers.None); Assert.True(w.Buttons[0].IsFocused);
        w.KeyPressQwerty(PhysicalKey.Space, RawInputModifiers.None); w.KeyReleaseQwerty(PhysicalKey.Space, RawInputModifiers.None);
        Assert.Equal(0, w.Given); Assert.False(w.IsVisible);
    }

    [AvaloniaFact]
    public void QuestionPictures()
    {
        foreach (var theme in new[] { "dark", "light" })
        {
            Palette.Make(theme).Apply(Avalonia.Application.Current!);
            foreach (var (name, w) in new (string, QuestionWindow)[]
            {
                ("permission", DialogService.TunnelQuestion("Survival SMP")),
                ("confirm", new("Remove Survival SMP?", "Takes it out of the list. Your world and files stay on disk.", [new("Cancel"), new("Remove", "danger")], 0, 0, "trash", bad: true)),
            }) { Assert.True(new FileInfo(Shot.Save(w, $"{name}-{theme}")).Length > 3000); w.Close(); }
        }
        Palette.Dark.Apply(Avalonia.Application.Current!);
    }

    // ---- the Network page and Settings --------------------------------------------------------------

    [AvaloniaFact]
    public async Task StartTunnelAsksAndAfterTwoRefusalsThePageSaysSo()
    {
        using var t = Shot.Seed();
        var w = new MainWindow { Width = 1180, Height = 980 };
        var main = (MainViewModel)w.DataContext!;
        main.Open(AppServices.Store.All[1].Id, ServerSection.Network);
        var d = new FakeDialogs(); Dialogs.Current = d;                  // after the window, which installs its own
        var vm = Assert.IsType<NetworkViewModel>(Assert.IsType<ServerDetailViewModel>(main.Content).Section);
        w.Show();
        for (var i = 1; i <= 2; i++)
        {
            Assert.False(vm.TunnelBlocked);
            vm.StartTunnelCommand.Execute(null);
            for (var n = 0; n < 100 && d.Asked.Count < i; n++) { await Task.Delay(10); Avalonia.Threading.Dispatcher.UIThread.RunJobs(); }
            await Task.Delay(30); Avalonia.Threading.Dispatcher.UIThread.RunJobs();
            Assert.Equal(i, d.Asked.Count); Assert.False(vm.TunnelRunning);
        }
        Assert.True(vm.TunnelBlocked); Assert.False(vm.StartTunnelCommand.CanExecute(null));
        Shot.Save(w, "network-blocked");
        vm.OpenSettingsCommand.Execute(null);
        var settings = Assert.IsType<AppSettingsViewModel>(main.Content);
        Assert.True(settings.HasTunnelAnswer); Assert.False(settings.TunnelAllowed);
        settings.TunnelAllowed = true;
        Assert.True(AppServices.Settings.TunnelAllowed);
        settings.AskTunnelAgainCommand.Execute(null);
        Assert.Null(AppServices.Settings.TunnelAllowed); Assert.False(settings.HasTunnelAnswer);
        w.Close();
    }
}
