using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Presenters;
using Avalonia.Controls.Primitives;

namespace CraftPanel.App.Controls;

/// <summary>
/// just UI's ButtonGroup, "the corner game": <c>RadioButton.seg</c> buttons in a row, equally wide, with round outer corners
/// and small touching ones. The chosen one becomes a pill, and its neighbours round off towards it.
/// The same as <c>CPSegmentedPicker</c> in the Mac app. Use it directly or as an ItemsPanel.
/// </summary>
public class SegmentRow : Panel
{
    const double Gap = 4;
    const double Outer = 20, Touching = 6, NearChosen = 14;

    /// <summary>The corner rule, as plain numbers so it can be tested. <paramref name="chosen"/> is -1 when nothing is.</summary>
    public static (double Left, double Right) Corners(int i, int count, int chosen)
    {
        if (i == chosen) return (Outer, Outer);
        return (i == 0 ? Outer : i - 1 == chosen ? NearChosen : Touching,
                i == count - 1 ? Outer : i + 1 == chosen ? NearChosen : Touching);
    }

    public SegmentRow() => AddHandler(ToggleButton.IsCheckedChangedEvent, (_, _) => Round());

    List<Control> Shown => Children.Where(c => c.IsVisible).ToList();

    static ToggleButton? ButtonIn(Control c) => c as ToggleButton ?? (c as ContentPresenter)?.Child as ToggleButton;

    void Round()
    {
        var buttons = Shown.Select(ButtonIn).ToList();
        var chosen = buttons.FindIndex(b => b?.IsChecked == true);
        for (var i = 0; i < buttons.Count; i++)
        {
            var (l, r) = Corners(i, buttons.Count, chosen);
            if (buttons[i] is { } b) b.CornerRadius = new CornerRadius(l, r, r, l);
        }
    }

    protected override Size MeasureOverride(Size room)
    {
        var shown = Shown;
        if (shown.Count == 0) return default;
        var gaps = Gap * (shown.Count - 1);
        var each = double.IsInfinity(room.Width) ? double.PositiveInfinity : Math.Max(0, (room.Width - gaps) / shown.Count);
        double widest = 0, high = 0;
        foreach (var c in shown) { c.Measure(new Size(each, room.Height)); widest = Math.Max(widest, c.DesiredSize.Width); high = Math.Max(high, c.DesiredSize.Height); }
        return new Size(Math.Min(widest * shown.Count + gaps, room.Width), high);
    }

    protected override Size ArrangeOverride(Size size)
    {
        var shown = Shown;
        var each = shown.Count == 0 ? 0 : Math.Max(0, (size.Width - Gap * (shown.Count - 1)) / shown.Count);
        for (var i = 0; i < shown.Count; i++) shown[i].Arrange(new Rect(i * (each + Gap), 0, each, size.Height));
        Round();
        return size;
    }
}
