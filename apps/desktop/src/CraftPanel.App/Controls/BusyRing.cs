using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Presenters;
using Avalonia.Controls.Shapes;
using Avalonia.Media;

namespace CraftPanel.App.Controls;

/// <summary>
/// just UI's Spinner: a thin ring with one bright quarter, once round in 0.8 s (the turning is in Controls.axaml). In the
/// colour of the words beside it. The same as <c>CPSpinner</c> in the Mac app.
/// </summary>
public class BusyRing : Panel
{
    public static readonly StyledProperty<IBrush?> ForegroundProperty = AvaloniaProperty.Register<BusyRing, IBrush?>(nameof(Foreground));
    public IBrush? Foreground { get => GetValue(ForegroundProperty); set => SetValue(ForegroundProperty, value); }

    public BusyRing()
    {
        var ring = new Ellipse { StrokeThickness = 2, Opacity = 0.2 };
        var quarter = new Arc { StartAngle = 225, SweepAngle = 90, StrokeThickness = 2, Classes = { "turning" } };
        ring.Bind(Shape.StrokeProperty, this.GetObservable(ForegroundProperty));
        quarter.Bind(Shape.StrokeProperty, this.GetObservable(ForegroundProperty));
        Children.Add(ring); Children.Add(quarter);
        IsHitTestVisible = false;
    }
}

/// <summary>What a button is drawn with: its box with the words, and the ring straight before the words while it works.</summary>
public class ButtonFace : Panel
{
    public const double Gap = 8;

    protected override Size ArrangeOverride(Size size)
    {
        var box = Children.OfType<ContentPresenter>().First();
        box.Arrange(new Rect(size));
        foreach (var ring in Children.OfType<BusyRing>().Where(r => r.IsVisible))
        {
            var words = box.Child?.Bounds ?? default;
            ring.Arrange(new Rect(new Point(words.X - Gap - ring.DesiredSize.Width, (size.Height - ring.DesiredSize.Height) / 2), ring.DesiredSize));
        }
        return size;
    }
}
