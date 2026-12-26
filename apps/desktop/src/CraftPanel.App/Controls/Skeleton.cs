using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Layout;
using CraftPanel.Core.Performance;

namespace CraftPanel.App.Controls;

/// <summary>
/// Grey bars where the rows will be, so a list doesn't jump when it arrives. They breathe slowly, one after the other;
/// in Light mode they stand still. The same as <c>CPSkeleton</c> in the Mac app.
/// </summary>
public class Skeleton : StackPanel
{
    /// <summary>How many rows; set it before the control is shown.</summary>
    public int Rows { get; set; } = 4;

    public Skeleton()
    {
        Spacing = 6;
        AutomationProperties.SetName(this, "Loading…");
    }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        if (Children.Count == 0) for (var i = 0; i < Rows; i++) Children.Add(Row(i));
        Breathe();
    }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == IsVisibleProperty) Breathe();
    }

    /// <summary>
    /// Only while it is on screen: an animation that nobody sees still costs power. The movement itself is in
    /// Styles/Controls.axaml: started from code, Avalonia refuses an animation without an end.
    /// </summary>
    void Breathe() { foreach (var row in Children) row.Classes.Set("breathing", IsVisible && !LightMode.Current.Active); }

    static Control Row(int i)
    {
        Border Bar(double width, double height, string colour)
        {
            var b = new Border { Width = width, Height = height, CornerRadius = new CornerRadius(height / 2), HorizontalAlignment = HorizontalAlignment.Left };
            b.Bind(Border.BackgroundProperty, Application.Current!.GetResourceObservable(colour));
            return b;
        }
        var row = new Border
        {
            Height = 57, CornerRadius = new CornerRadius(14), Padding = new Thickness(18, 0), ClipToBounds = true,
            Child = new StackPanel { Spacing = 8, VerticalAlignment = VerticalAlignment.Center, Children = { Bar(i % 2 == 0 ? 180 : 140, 14, "Cp.Surface4"), Bar(i % 2 == 0 ? 260 : 300, 11, "Cp.Surface3") } },
        };
        row.Bind(Border.BackgroundProperty, Application.Current!.GetResourceObservable("Cp.Surface2"));
        return row;
    }
}
