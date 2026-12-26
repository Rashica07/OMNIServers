using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.VisualTree;

namespace CraftPanel.App.Controls;

/// <summary>
/// Rows of the sidebar that belong together: 3 apart, large corners outside, small where they touch, and the chosen one is
/// a pill (just UI's corner game going down). Holds <see cref="SideRow"/>s, or list items as an ItemsPanel. The same as
/// <c>CPSidebar</c> and <c>CPCorners.column</c> in the Mac app.
/// </summary>
public class SideList : StackPanel
{
    public const double RowHeight = 46;

    static SideList()
    {
        SideRow.OnProperty.Changed.AddClassHandler<SideRow>((r, _) => (r.Parent as SideList)?.Round());
        SelectingItemsControl.IsSelectedProperty.Changed.AddClassHandler<ListBoxItem>((r, _) => (r.GetVisualParent() as SideList)?.Round());
    }

    public SideList() => Spacing = 3;

    /// <summary>The corners of row <paramref name="i"/>. <paramref name="chosen"/> is -1 when none is.</summary>
    public static (double Top, double Bottom) Corners(int i, int count, int chosen) =>
        i == chosen ? (RowHeight / 2, RowHeight / 2) : SegmentRow.Corners(i, count, chosen);

    void Round()
    {
        var rows = Children.OfType<TemplatedControl>().Where(r => r.IsVisible).ToList();
        var chosen = rows.FindIndex(r => r is SideRow { On: true } or ListBoxItem { IsSelected: true });
        for (var i = 0; i < rows.Count; i++)
        {
            var (top, bottom) = Corners(i, rows.Count, chosen);
            rows[i].CornerRadius = new CornerRadius(top, top, bottom, bottom);
        }
    }

    protected override Size ArrangeOverride(Size size) { Round(); return base.ArrangeOverride(size); }
}

/// <summary>A place to go in the sidebar: icon and title, or only the icon with the class <c>rail</c>.</summary>
[Avalonia.Controls.Metadata.PseudoClasses(":on")]
public class SideRow : Button
{
    public static readonly StyledProperty<string?> IconProperty = AvaloniaProperty.Register<SideRow, string?>(nameof(Icon));
    public static readonly StyledProperty<string?> TextProperty = AvaloniaProperty.Register<SideRow, string?>(nameof(Text));
    public static readonly StyledProperty<bool> OnProperty = AvaloniaProperty.Register<SideRow, bool>(nameof(On));
    public string? Icon { get => GetValue(IconProperty); set => SetValue(IconProperty, value); }
    public string? Text { get => GetValue(TextProperty); set => SetValue(TextProperty, value); }
    /// <summary>This is the page on screen.</summary>
    public bool On { get => GetValue(OnProperty); set => SetValue(OnProperty, value); }
    protected override Type StyleKeyOverride => typeof(SideRow);

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == TextProperty) AutomationProperties.SetName(this, Text);
        if (change.Property != OnProperty) return;
        PseudoClasses.Set(":on", On);
        AutomationProperties.SetItemStatus(this, On ? "Selected" : null);
    }
}

/// <summary>Words in the colour of a state (<c>ok</c>, <c>warn</c>, <c>bad</c>).</summary>
public class ToneText : TextBlock
{
    public static readonly StyledProperty<string?> ToneProperty = AvaloniaProperty.Register<ToneText, string?>(nameof(Tone));
    public string? Tone { get => GetValue(ToneProperty); set => SetValue(ToneProperty, value); }
    protected override Type StyleKeyOverride => typeof(TextBlock);

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == ToneProperty) ToneClasses.Apply(this, Tone);
    }
}
