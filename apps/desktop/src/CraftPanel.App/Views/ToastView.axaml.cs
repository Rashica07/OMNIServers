using Avalonia;
using Avalonia.Animation;
using Avalonia.Animation.Easings;
using Avalonia.Controls;
using Avalonia.Interactivity;
using Avalonia.Media;
using Avalonia.Styling;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.Core.Performance;

namespace CraftPanel.App.Views;

public partial class ToastView : UserControl
{
    public ToastView() => InitializeComponent();

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        Countdown.IsVisible = !LightMode.Current.Active;
        if (DataContext is ToastItem t && Countdown.IsVisible)
            _ = Motion.Run(TimeSpan.FromSeconds(t.Seconds), new LinearEasing(), (ScaleTransform.ScaleXProperty, 1, 0)).RunAsync(Countdown);
    }

    void OnClose(object? sender, RoutedEventArgs e) { if (DataContext is ToastItem t) ToastService.Shared.Dismiss(t); }

    void OnOpenChat(object? sender, RoutedEventArgs e)
    {
        if (DataContext is not ToastItem { ServerId: { } id } t) return;
        (TopLevel.GetTopLevel(this)?.DataContext as MainViewModel)?.Open(id, ServerSection.Chat);
        ToastService.Shared.Dismiss(t);
    }
}

/// <summary>A notice slides up from the bottom while it fades in, and leaves the same way.</summary>
public sealed class ToastTransition : IPageTransition
{
    public async Task Start(Visual? from, Visual? to, bool forward, CancellationToken stop)
    {
        var quiet = LightMode.Current.Active;
        double low = quiet ? 0 : 60;
        await Task.WhenAll(Leave(), Come());

        async Task Leave()
        {
            if (from is null) return;
            await Motion.Run(TimeSpan.FromSeconds(quiet ? 0.15 : 0.35), Motion.Curve, (TranslateTransform.YProperty, 0, low), (Visual.OpacityProperty, 1, 0)).RunAsync(from, stop);
            // Stopped halfway means the next notice is already coming in, maybe in this very place: hiding it now would hide that one.
            if (!stop.IsCancellationRequested) from.IsVisible = false;
        }

        async Task Come()
        {
            if (to is null) return;
            to.IsVisible = true;
            await Motion.Run(TimeSpan.FromSeconds(quiet ? 0.15 : 0.5), Motion.Curve, (TranslateTransform.YProperty, low, 0), (Visual.OpacityProperty, 0, 1)).RunAsync(to, stop);
        }
    }
}

/// <summary>just UI's movement.</summary>
public static class Motion
{
    /// <summary>Quick at first, then settling.</summary>
    public static readonly Easing Curve = new SplineEasing(0.16, 1, 0.3, 1);

    /// <summary>
    /// Moves values from one number to another and leaves them there. Movement goes through TranslateTransform and
    /// ScaleTransform: Avalonia can't animate RenderTransform itself from code, it throws the moment it starts.
    /// </summary>
    public static Animation Run(TimeSpan time, Easing easing, params (AvaloniaProperty Property, double From, double To)[] values)
    {
        KeyFrame start = new() { Cue = new Cue(0) }, end = new() { Cue = new Cue(1) };
        foreach (var (property, from, to) in values) { start.Setters.Add(new Setter(property, from)); end.Setters.Add(new Setter(property, to)); }
        return new Animation { Duration = time, Easing = easing, FillMode = FillMode.Forward, Children = { start, end } };
    }
}
