using System.Collections.ObjectModel;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.VisualTree;
using CraftPanel.App.Controls;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core.Performance;
using Xunit;

namespace CraftPanel.Tests;

/// <summary>What moves (docs/design.md, section 4): the sidebar, pages and dialogs; and where the sidebar's button stands.</summary>
public class MovementTests
{
    sealed record Item(string Key) : IRow;

    [AvaloniaFact]
    public void OnlyRowsThatWereNotThereBeforeComeIn()
    {
        var rows = new ObservableCollection<Item>();
        var list = new ItemsControl { ItemsSource = rows };
        Movement.SetArrives(list, Arrival.Fade);
        var w = new Window { Width = 300, Height = 300, Content = list };
        w.Show(); Movement.Apply(w); Shot.Settle(800);
        var before = Movement.Arrived;

        rows.Add(new Item("a")); rows.Add(new Item("b")); Shot.Settle(600);
        Assert.Equal(before + 2, Movement.Arrived);
        Assert.All(list.GetRealizedContainers(), c => Assert.Equal(1, c.Opacity));

        rows.Clear(); rows.Add(new Item("a")); rows.Add(new Item("b")); Shot.Settle(100);       // the same list, read again
        Assert.Equal(before + 2, Movement.Arrived);
        rows.Add(new Item("c")); Shot.Settle(600);
        Assert.Equal(before + 3, Movement.Arrived);
        w.Close();
    }

    [AvaloniaFact]
    public void AWindowThatDoesNotMoveHasItsRowsSimplyThere()
    {
        var rows = new ObservableCollection<Item>();
        var list = new ItemsControl { ItemsSource = rows };
        Movement.SetArrives(list, Arrival.Drop);
        var w = new Window { Width = 300, Height = 300, Content = list };
        w.Show(); Shot.Settle(100);
        var before = Movement.Arrived;
        rows.Add(new Item("a")); Shot.Settle(100);
        Assert.Equal(before, Movement.Arrived);
        w.Close();
    }

    [AvaloniaFact]
    public void ThePictureBreathesOnlyInAWindowThatMoves()
    {
        static double Lowest(bool moves)
        {
            var picture = new Image { Width = 40, Height = 40, Classes = { "breathing" } };
            var w = new Window { Width = 200, Height = 100, Content = new Border { Child = picture } };
            w.Show();
            if (moves) Movement.Apply(w);
            var lowest = 1.0;
            for (var i = 0; i < 12; i++) { Shot.Settle(100); lowest = Math.Min(lowest, picture.Opacity); }
            w.Close();
            return lowest;
        }
        Assert.Equal(1, Lowest(false));
        Assert.True(Lowest(true) < 0.9);
    }

    static (MainWindow Window, TempDir Dir) Open()
    {
        var dir = HomePictures.Home(2);
        Dialogs.Current = new FakeDialogs();
        Palette.Dark.Apply(Application.Current!);
        var w = new MainWindow { Width = 1180, Height = 780 };
        Dialogs.Current = new FakeDialogs();
        w.Show(); Shot.Settle(300);
        return (w, dir);
    }

    static void Close(Window w, TempDir dir) { w.Close(); dir.Dispose(); ToastService.Shared.Clear(); }

    static MainViewModel Main(Window w) => (MainViewModel)w.DataContext!;
    static T Find<T>(Window w, Func<T, bool> which) where T : Control => w.GetVisualDescendants().OfType<T>().First(c => c.IsEffectivelyVisible && which(c));

    static Point ToggleAt(Window w) =>
        Find<Button>(w, b => ToolTip.GetTip(b) is "Shrink the sidebar to icons" or "Show the full sidebar").TranslatePoint(default, w)!.Value;

    [AvaloniaFact]
    public void TheSidebarButtonStandsAtTheSameSpotInBothWidths()
    {
        var (w, dir) = Open();
        try
        {
            Main(w).SidebarCollapsed = false; Shot.Settle(100);
            var wide = ToggleAt(w);
            Main(w).SidebarCollapsed = true; Shot.Settle(100);
            Assert.Equal(wide, ToggleAt(w));
            Main(w).SidebarCollapsed = false; Shot.Settle(100);
            Assert.Equal(wide, ToggleAt(w));
        }
        finally { Close(w, dir); }
    }

    [AvaloniaFact]
    public void TheSidebarGlidesShutAndOpen()
    {
        var (w, dir) = Open();
        try
        {
            Main(w).SidebarCollapsed = false; Shot.Settle(100);
            Movement.Apply(w); Shot.Settle(100);
            var side = w.FindControl<Border>("Side")!;
            foreach (var (collapsed, end) in new[] { (true, 76.0), (false, 250.0) })
            {
                var seen = new List<double>();
                void Note(object? s, AvaloniaPropertyChangedEventArgs e) { if (e.Property == Layoutable_Width) seen.Add((double)e.NewValue!); }
                side.PropertyChanged += Note;
                Main(w).SidebarCollapsed = collapsed; Shot.Settle(700);
                side.PropertyChanged -= Note;
                Assert.Contains(seen, v => v > 77 && v < 249);
                Assert.Equal(end, side.Bounds.Width);
            }
        }
        finally { Close(w, dir); }
    }

    static AvaloniaProperty Layoutable_Width => Avalonia.Layout.Layoutable.WidthProperty;

    [AvaloniaFact]
    public void ANewPageComesInAndEndsFullyShown()
    {
        var (w, dir) = Open();
        try
        {
            var host = w.GetVisualDescendants().OfType<PageHost>().First();
            var main = Main(w);
            main.Open(main.Servers[0].Id); Shot.Settle(200);
            Assert.Equal(0, host.Moves);                 // a window that doesn't move: nothing does
            Movement.Apply(w); Shot.Settle(100);
            main.ShowOverviewCommand.Execute(null); Shot.Settle(700);
            Assert.Equal(1, host.Moves);
            Assert.Equal(1, host.Opacity);
        }
        finally { Close(w, dir); }
    }

    [AvaloniaFact]
    public void ADialogRisesAsItOpensAndEndsFullyShown()
    {
        var body = new Border { Width = 100, Height = 50 };
        var w = new Window { Width = 300, Height = 200, Content = body };
        Movement.Apply(w);
        w.Show(); Shot.Settle(800);
        Assert.Contains("sheet", w.Classes);
        Assert.Equal(1, body.Opacity);
        w.Close();
    }

    [AvaloniaFact]
    public void LightModeKeepsEverythingStill()
    {
        var before = LightMode.Current;
        try
        {
            LightMode.Current = new LightDecision(true, false, "test");
            var w = new Window();
            Movement.Apply(w);
            Assert.DoesNotContain("moving", w.Classes);
        }
        finally { LightMode.Current = before; }
    }

    [AvaloniaFact]
    public void TheMainWindowMovesButDoesNotRise()
    {
        var (w, dir) = Open();
        try
        {
            Movement.Apply(w);
            Assert.Contains("moving", w.Classes);
            Assert.DoesNotContain("sheet", w.Classes);
        }
        finally { Close(w, dir); }
    }
}
