using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;
using Avalonia.VisualTree;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using Xunit;

namespace CraftPanel.Tests;

/// <summary>Notices at the bottom of the window. The same rules as the Mac app's (<c>ToastsTests.swift</c>).</summary>
public class ToastTests
{
    static ToastService Fresh() { var s = new ToastService(); return s; }
    static void Say(ToastService s, string title, string tone = "ok") { s.Show(title, tone: tone); Dispatcher.UIThread.RunJobs(); }

    [AvaloniaFact]
    public void ANewNoticeTakesThePlaceOfTheOldOne()
    {
        var s = Fresh(); Say(s, "One"); Say(s, "Two");
        Assert.Equal("Two", s.Current!.Title); Assert.Equal(5, s.Current.Seconds);
        s.Dismiss(s.Current); Assert.Null(s.Current);
    }

    [AvaloniaFact]
    public void NothingHidesAnErrorAndTheNewestComesAfterIt()
    {
        var s = Fresh(); s.Error("Couldn't start"); Dispatcher.UIThread.RunJobs();
        var error = s.Current!; Assert.True(error.IsBad); Assert.Equal(8, error.Seconds);
        Say(s, "Copied"); Say(s, "Saved"); Assert.Equal("Couldn't start", s.Current!.Title);
        s.Dismiss(error); Assert.Equal("Saved", s.Current!.Title);
        s.Dismiss(error); Assert.Equal("Saved", s.Current!.Title);      // an old timer can't close a newer notice
        s.Error("A"); s.Error("B"); Dispatcher.UIThread.RunJobs(); Assert.Equal("B", s.Current!.Title); Assert.Null(s.Next);
        s.Clear();
    }

    [AvaloniaFact]
    public void ItSlidesInCountsDownAndLeavesByItself()
    {
        using var t = Shot.Seed();
        Palette.Dark.Apply(Avalonia.Application.Current!);
        ToastService.Shared.Clear();
        var w = new MainWindow { Width = 1000, Height = 700 }; w.Show();
        ToastService.Shared.Show("Address copied", "play.example.com", "copy", "ok", seconds: 1); Shot.Settle(700);
        var toast = Assert.Single(w.GetVisualDescendants().OfType<ToastView>());
        Assert.Equal(60, toast.Bounds.Height); Assert.Equal(1, toast.FindAncestorOfType<Control>()!.Opacity);
        var line = toast.GetVisualDescendants().OfType<Border>().First(b => b.Name == "Countdown");
        Assert.Equal(0.5, line.Opacity); Assert.True(line.RenderTransform!.Value.M11 < 0.6);     // more than a third has run out
        Shot.Save(w, "toast");
        Shot.Settle(1200);
        Assert.Null(ToastService.Shared.Current); Assert.DoesNotContain(w.GetVisualDescendants().OfType<ToastView>(), v => v.IsEffectivelyVisible);
        w.Close();
    }

    [AvaloniaFact]
    public void QuickNoticesEndWithTheLastOneInFullView()
    {
        using var t = Shot.Seed();
        ToastService.Shared.Clear();
        var w = new MainWindow { Width = 1000, Height = 700 }; w.Show();
        foreach (var gap in new[] { 40, 150, 700 })
        {
            foreach (var n in new[] { "One", "Two", "Three" }) { ToastService.Shared.Show(n + gap); Shot.Settle(gap); }
            Shot.Settle(900);
            var seen = Assert.Single(w.GetVisualDescendants().OfType<ToastView>(), v => v.IsEffectivelyVisible);
            Assert.Equal("Three" + gap, ((ToastItem)seen.DataContext!).Title);
            var holder = seen.FindAncestorOfType<Avalonia.Controls.Presenters.ContentPresenter>()!;
            Assert.Equal(1, holder.Opacity, 2);
            Assert.True(seen.TranslatePoint(default, w)!.Value.Y is > 500 and < 640);
        }
        ToastService.Shared.Clear(); w.Close();
    }

    [AvaloniaFact]
    public void OpenChatGoesToThatServersChat()
    {
        using var t = Shot.Seed();
        ToastService.Shared.Clear();
        var w = new MainWindow { Width = 1000, Height = 700 }; w.Show();
        var id = AppServices.Store.All[1].Id;
        ToastService.Shared.Show("Steve joined", "Survival SMP · 1 online", "user-plus", "info", id); Shot.Settle(200);
        var b = w.GetVisualDescendants().OfType<ToastView>().Single().GetVisualDescendants().OfType<Button>().First(x => x.Content as string == "Open chat");
        b.RaiseEvent(new Avalonia.Interactivity.RoutedEventArgs(Button.ClickEvent)); Dispatcher.UIThread.RunJobs();
        var detail = Assert.IsType<ServerDetailViewModel>(((MainViewModel)w.DataContext!).Content);
        Assert.Equal(id, detail.Server.Id); Assert.IsType<ChatViewModel>(detail.Section); Assert.Null(ToastService.Shared.Current);
        w.Close();
    }
}
