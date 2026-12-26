using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;

namespace CraftPanel.App.Controls;

/// <summary>Where the keyboard is: a 2 px ring, 2 px away from the control and with its corners. The same as <c>cpFocusRing</c> in the Mac app.</summary>
public class FocusRing : Border
{
    /// <summary>The space between the control and the ring. 0 or less draws the ring on the control itself, for rows that fill their list.</summary>
    public double Gap { get; set; } = 2;

    protected override Type StyleKeyOverride => typeof(FocusRing);

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        IsHitTestVisible = false;
        BorderThickness = new Thickness(2);
        var around = Math.Max(Gap + 2, 0);
        Margin = new Thickness(-around);
        var r = AdornerLayer.GetAdornedElement(this) is TemplatedControl t ? t.CornerRadius : default;
        CornerRadius = new CornerRadius(r.TopLeft + around, r.TopRight + around, r.BottomRight + around, r.BottomLeft + around);
    }
}
