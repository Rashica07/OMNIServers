using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.VisualTree;
using Xunit;

namespace CraftPanel.Tests;

/// <summary>"Nothing is wider than what holds it", checked on the laid-out tree instead of by looking at a picture.</summary>
public static class LayoutRules
{
    /// <summary>Everything on screen that reaches past the left or right edge of the window, or of the card it stands in.
    /// What lies inside something that scrolls sideways or cuts off (a list row, a long line in a box) is that thing's affair.</summary>
    public static List<string> StickingOut(Window w)
    {
        var found = new List<string>();
        foreach (var c in w.GetVisualDescendants().OfType<Control>())
        {
            // words, things to press and things to type in: what a person would miss
            if (c is not (TextBlock or Button or TextBox or ComboBox or ToggleSwitch or Slider or CraftPanel.App.Controls.Switch or NumericUpDown)) continue;
            if (!c.IsEffectivelyVisible || c.Bounds.Width <= 0 || c.GetVisualAncestors().Any(Scrolls)) continue;
            if (c.GetVisualAncestors().OfType<TemplatedControl>().Any(a => a is TextBox or NumericUpDown or ComboBox or Slider or ScrollBar)) continue;
            if (c.TranslatePoint(default, w) is not { } at) continue;
            var (left, right) = (at.X, at.X + c.Bounds.Width);
            if (left < -0.5 || right > w.ClientSize.Width + 0.5) found.Add($"{Describe(c)} {left:0}–{right:0} of the window's {w.ClientSize.Width:0}");
            else if (c.GetVisualAncestors().OfType<Border>().FirstOrDefault(b => b.Classes.Contains("card") || b.Classes.Contains("stat")) is { } card && card.TranslatePoint(default, w) is { } from
                     && (left < from.X - 0.5 || right > from.X + card.Bounds.Width + 0.5))
                found.Add($"{Describe(c)} {left:0}–{right:0} of its card's {from.X:0}–{from.X + card.Bounds.Width:0}");
        }
        return found;
    }

    public static void NothingSticksOut(Window w, string where)
    {
        var found = StickingOut(w);
        Assert.True(found.Count == 0, $"{where}: {string.Join("; ", found.Take(6))}");
    }

    /// <summary>No two things to press or type in lie on top of each other.</summary>
    public static void NothingOverlaps(Window w, string where)
    {
        var all = w.GetVisualDescendants().OfType<Control>()
            .Where(c => c is Button or TextBox or ComboBox or CraftPanel.App.Controls.Switch or NumericUpDown && c.IsEffectivelyVisible && c.Bounds is { Width: > 0, Height: > 0 })
            .Where(c => !c.GetVisualAncestors().OfType<TemplatedControl>().Any(a => a is TextBox or NumericUpDown or ComboBox or Slider or ScrollBar))
            // a row of a list that is itself pressed holds its own buttons
            .Select(c => (Control: c, At: c.TranslatePoint(default, w), Scroller: c.GetVisualAncestors().OfType<ScrollViewer>().FirstOrDefault()))
            .Where(x => x.At is not null)
            .Select(x => (x.Control, x.Scroller, Box: new Rect(x.At!.Value, x.Control.Bounds.Size).Deflate(1)))
            .ToList();
        var found = new List<string>();
        for (var i = 0; i < all.Count; i++)
            for (var j = i + 1; j < all.Count; j++)
            {
                var (a, b) = (all[i], all[j]);
                // what stands outside a scrolling area (a save bar) may lie over what scrolls under it
                if (a.Scroller != b.Scroller || !a.Box.Intersects(b.Box)) continue;
                if (a.Control.GetVisualAncestors().Contains(b.Control) || b.Control.GetVisualAncestors().Contains(a.Control)) continue;
                found.Add($"{Describe(a.Control)} and {Describe(b.Control)}");
            }
        Assert.True(found.Count == 0, $"{where}: on top of each other: {string.Join("; ", found.Take(6))}");
    }

    static bool Scrolls(Visual v) => v is ScrollViewer s && s.HorizontalScrollBarVisibility is not (ScrollBarVisibility.Disabled or ScrollBarVisibility.Hidden);

    static string Describe(Control c) => c switch
    {
        TextBlock t => $"the words “{t.Text}”",
        Button { Content: string words } => $"the button “{words}”",
        TextBox t => $"a text box ({t.PlaceholderText ?? t.Text})",
        _ => c.GetType().Name,
    };
}
