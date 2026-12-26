using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Presenters;
using Avalonia.Media;
using Avalonia.Threading;
using Avalonia.VisualTree;
using CraftPanel.Core.Performance;

namespace CraftPanel.App.Services;

/// <summary>A very slight, slow swell on any button when it is clicked, like <c>WhooshEffect</c> in the Mac app. Installed once at startup.</summary>
public static class ClickShake
{
    public static void Install() =>
        Button.ClickEvent.AddClassHandler<Button>((b, _) => Run(b), Avalonia.Interactivity.RoutingStrategies.Bubble);

    /// <summary>
    /// One slow, soft swell (a slight zoom in and back, no movement): eased in and out, ending exactly at scale 1.
    /// </summary>
    public static IReadOnlyList<double> Frames(double travel = 0.014, int count = 48)
    {
        var f = new List<double>();
        for (var i = 1; i < count; i++)
        {
            var t = i / (double)count;
            var eased = t * t * t * (t * (t * 6 - 15) + 10); // smootherstep
            f.Add(1 + travel * Math.Sin(eased * Math.PI));
        }
        f.Add(1);
        return f;
    }

    /// <summary>The swell is on the inside of the button: its own movement (hover up, press down) belongs to Styles/Controls.axaml.</summary>
    static void Run(Button b)
    {
        if (b.Tag is "noshake" || LightMode.Current.Active) return;
        if (b.GetVisualDescendants().OfType<ContentPresenter>().FirstOrDefault(p => p.Name == "PART_ContentPresenter") is not { } c) return;
        var frames = Frames();
        var i = 0;
        var timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(16) };
        timer.Tick += (_, _) =>
        {
            // ClearValue and not null: a null would stay as a value of its own and block every later style.
            if (i >= frames.Count) { timer.Stop(); c.ClearValue(Visual.RenderTransformProperty); return; }
            var k = frames[i++]; c.RenderTransform = new ScaleTransform(k, k);
        };
        timer.Start();
    }
}
