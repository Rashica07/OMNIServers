using Avalonia;
using Avalonia.Animation;
using System.Runtime.CompilerServices;
using Avalonia.Controls;
using Avalonia.Media;
using CraftPanel.App.ViewModels;
using CraftPanel.App.Views;
using CraftPanel.Core;
using CraftPanel.Core.Performance;

namespace CraftPanel.App.Controls;

/// <summary>
/// Which windows move (docs/design.md, section 4). A window that does gets the class "moving", and the styles that
/// animate only match under it. In Light mode nothing gets it, so a slow or remote PC draws each screen once.
/// </summary>
public static class Movement
{
    /// <summary>Once, when the app starts. The tests don't call it, so their pictures never show a screen halfway.</summary>
    public static void Install() => Control.LoadedEvent.AddClassHandler<Window>((w, _) => Apply(w));

    public static void Apply(Window w)
    {
        if (LightMode.Current.Active || w.Classes.Contains("moving")) return;
        w.Classes.Add("moving");
        // Dialogs and wizards rise as they open. The main window is just there.
        // Done in code and not as a style: a style that animates a position takes over the RenderTransform of every
        // control it might ever match, which broke the buttons' hover lift.
        if (w is Views.MainWindow || w.Content is not Visual body) return;
        w.Classes.Add("sheet");
        _ = Motion.Run(TimeSpan.FromSeconds(0.42), Motion.Curve, (TranslateTransform.YProperty, 12, 0), (Visual.OpacityProperty, 0, 1)).RunAsync(body);
    }

    public static bool On(Visual v) => !LightMode.Current.Active && TopLevel.GetTopLevel(v) is Window w && w.Classes.Contains("moving");

    /// <summary>
    /// How rows that weren't in a list before come in. The lists are emptied and filled again on every reload, so what was
    /// there is remembered by <see cref="IRow.Key"/>: those stay put, and the list doesn't blink.
    /// </summary>
    public static readonly AttachedProperty<Arrival> ArrivesProperty = AvaloniaProperty.RegisterAttached<ItemsControl, Arrival>("Arrives", typeof(Movement));
    public static void SetArrives(ItemsControl list, Arrival how) => list.SetValue(ArrivesProperty, how);
    public static Arrival GetArrives(ItemsControl list) => list.GetValue(ArrivesProperty);

    static readonly ConditionalWeakTable<ItemsControl, HashSet<string>> Seen = new();

    /// <summary>How many rows have come in with movement, for the tests.</summary>
    public static int Arrived { get; private set; }

    static Movement() => ArrivesProperty.Changed.AddClassHandler<ItemsControl>((list, _) =>
    {
        list.ContainerPrepared -= Arrive;
        if (GetArrives(list) != Arrival.None) list.ContainerPrepared += Arrive;
    });

    static void Arrive(object? sender, ContainerPreparedEventArgs e)
    {
        var list = (ItemsControl)sender!;
        // a console warning is Core's, which knows nothing about lists: its own Id says which it is
        var key = list.Items[e.Index] switch { IRow r => r.Key, LogFinding f => f.Id, _ => null };
        if (key is null || !Seen.GetOrCreateValue(list).Add(key) || !On(list)) return;
        Arrived++;
        var time = TimeSpan.FromSeconds(0.28);
        _ = (GetArrives(list) == Arrival.Drop
            ? Motion.Run(time, Motion.Curve, (TranslateTransform.YProperty, -10, 0), (Visual.OpacityProperty, 0, 1))
            : Motion.Run(time, Motion.Curve, (Visual.OpacityProperty, 0, 1))).RunAsync(e.Container);
    }
}

/// <summary>How a new row comes in: not at all, fading, or fading as it drops into place.</summary>
public enum Arrival { None, Fade, Drop }

/// <summary>A row of a list that can say which row it is, after the list has been filled again.</summary>
public interface IRow { string Key { get; } }

/// <summary>
/// A place that holds one page at a time. A new page rises 10 px as it fades in, and the old one leaves at once, the
/// same as in the Mac app.
/// </summary>
public class PageHost : ContentControl
{
    protected override Type StyleKeyOverride => typeof(ContentControl);

    CancellationTokenSource? _move;

    /// <summary>How many pages have come in with movement.</summary>
    public int Moves { get; private set; }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        // The first page of all is simply there.
        if (change.Property != ContentProperty || change.OldValue is null || change.NewValue is null || !Movement.On(this)) return;
        _move?.Cancel();
        _move = new CancellationTokenSource();
        Moves++;
        _ = Motion.Run(TimeSpan.FromSeconds(0.35), Motion.Curve, (TranslateTransform.YProperty, 10, 0), (OpacityProperty, 0, 1)).RunAsync(this, _move.Token);
    }
}
