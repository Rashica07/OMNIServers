using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Presenters;
using Avalonia.Controls.Primitives;

namespace CraftPanel.App.Controls;

/// <summary>
/// Cards or tiles standing 4 apart, sharing the full width: as many beside each other as fit, and every row full. The cards
/// of a row are equally wide and equally high, and only the block's own corners are large. Use it directly or as an
/// ItemsPanel; each cell is a <see cref="Border"/>, which gets the class <c>wide</c> when it stands alone and has the room,
/// or a <see cref="ChoiceCard"/>: the chosen one is round, and the corners against it open up a little.
/// The same as <c>CPBlock</c> in the Mac app.
/// </summary>
public class Block : Panel
{
    public const double Gap = 4;
    const double Outer = 24, Touching = 6, NearChosen = 14, Wide = 520;

    /// <summary>The narrowest a cell may be, and the most of them beside each other.</summary>
    public double Least { get; set; } = 260;
    public int Most { get; set; } = 3;
    /// <summary>How many stand beside each other in every row, like "1,2,2", where that is part of the design and not of the room.</summary>
    public static readonly StyledProperty<string?> FixedProperty = AvaloniaProperty.Register<Block, string?>(nameof(Fixed));
    public string? Fixed { get => GetValue(FixedProperty); set => SetValue(FixedProperty, value); }
    static Block() => AffectsMeasure<Block>(FixedProperty);

    /// <summary>Shares <paramref name="count"/> things out over rows: four with room for three become 2 and 2, five become 3 and 2.</summary>
    public static int[] Rows(int count, double width, double least, int most)
    {
        if (count <= 0) return [];
        var fit = Math.Min(most, Math.Max(1, (int)((width + Gap) / (least + Gap))));
        var rows = (count + fit - 1) / fit;
        return [.. Enumerable.Range(0, rows).Select(r => count / rows + (r < count % rows ? 1 : 0))];
    }

    /// <summary>
    /// The corners of every cell: large where the block itself ends, and all round for the chosen one. The corners that lie
    /// against the chosen one open up a little, like in <see cref="SegmentRow"/>.
    /// </summary>
    public static CornerRadius[] Corners(int[] rows, int chosen = -1, double outer = Outer)
    {
        var cells = rows.SelectMany((count, r) => Enumerable.Range(0, count).Select(i => (Row: r, Left: (double)i / count, Right: (double)(i + 1) / count))).ToArray();
        return [.. cells.Select((c, i) =>
        {
            double At(bool top, bool left)
            {
                if (i == chosen || c.Row == (top ? 0 : rows.Length - 1) && (left ? c.Left == 0 : c.Right == 1)) return outer;
                if (chosen < 0 || chosen >= cells.Length) return Touching;
                var on = cells[chosen];
                var x = left ? c.Left + .001 : c.Right - .001;              // just inside the card, so a diagonal neighbour doesn't count
                var beside = on.Row == c.Row && Math.Abs((left ? c.Left : c.Right) - (left ? on.Right : on.Left)) < .001;
                var above = on.Row == c.Row + (top ? -1 : 1) && x > on.Left && x < on.Right;
                return beside || above ? NearChosen : Touching;
            }
            return new CornerRadius(At(true, true), At(true, false), At(false, false), At(false, true));
        })];
    }

    static double CellWidth(double width, int count) => Math.Max(0, (width - Gap * (count - 1)) / count);

    List<Control> Shown => Children.Where(c => c.IsVisible).ToList();

    static Control? Face(Control cell)
    {
        if (cell is not ContentPresenter p) return cell;
        p.ApplyTemplate();          // its content is only made when it is first measured
        return p.Child;
    }

    /// <summary>Gives every cell its corners, again when another one is chosen.</summary>
    public void Round()
    {
        var faces = Shown.Select(Face).ToList();
        if (faces.Count != _counts.Sum()) return;       // not measured yet
        var corners = Corners(_counts, faces.FindIndex(f => f is ChoiceCard { On: true }));
        for (var i = 0; i < faces.Count; i++)
            if (faces[i] is Border b) b.CornerRadius = corners[i]; else if (faces[i] is TemplatedControl t) t.CornerRadius = corners[i];
    }
    int[] _counts = [];

    /// <summary>The cells of each row, with their width and the height of the highest.</summary>
    List<(List<Control> Cells, double Width, double Height)> _rows = [];

    protected override Size MeasureOverride(Size room)
    {
        var shown = Shown;
        var width = double.IsInfinity(room.Width) ? 800 : room.Width;
        var rows = Fixed?.Split(',').Select(int.Parse).ToArray() is { } own && own.Sum() == shown.Count ? own : Rows(shown.Count, width, Least, Most);
        _counts = rows;
        Round();
        _rows = [];
        var first = 0;
        foreach (var count in rows)
        {
            var w = CellWidth(width, count);
            double high = 0;
            for (var i = first; i < first + count; i++)
            {
                (Face(shown[i]) as Border)?.Classes.Set("wide", count == 1 && w >= Wide);
                shown[i].Measure(new Size(w, double.PositiveInfinity));
                high = Math.Max(high, shown[i].DesiredSize.Height);
            }
            _rows.Add((shown.GetRange(first, count), w, high));
            first += count;
        }
        return new Size(double.IsInfinity(room.Width) ? width : room.Width, _rows.Sum(r => r.Height) + Gap * Math.Max(0, _rows.Count - 1));
    }

    protected override Size ArrangeOverride(Size size)
    {
        double y = 0;
        foreach (var (cells, _, height) in _rows)
        {
            var w = CellWidth(size.Width, cells.Count);
            for (var i = 0; i < cells.Count; i++) cells[i].Arrange(new Rect(i * (w + Gap), y, w, height));
            y += height + Gap;
        }
        return size;
    }
}

/// <summary>Buttons 8 apart: sharing the width equally, or with <see cref="Share"/> off each as wide as its words.</summary>
public class ButtonRow : Panel
{
    const double Gap = 8;
    public static readonly StyledProperty<bool> ShareProperty = AvaloniaProperty.Register<ButtonRow, bool>(nameof(Share), true);
    public bool Share { get => GetValue(ShareProperty); set => SetValue(ShareProperty, value); }
    static ButtonRow() => AffectsMeasure<ButtonRow>(ShareProperty);

    protected override Size MeasureOverride(Size room)
    {
        var shown = Children.Where(c => c.IsVisible).ToList();
        foreach (var c in shown) c.Measure(new Size(double.PositiveInfinity, room.Height));
        if (shown.Count == 0) return default;
        var gaps = Gap * (shown.Count - 1);
        var words = Share ? shown.Max(c => c.DesiredSize.Width) * shown.Count : shown.Sum(c => c.DesiredSize.Width);
        return new Size(Math.Min(room.Width, words + gaps), shown.Max(c => c.DesiredSize.Height));
    }

    protected override Size ArrangeOverride(Size size)
    {
        var shown = Children.Where(c => c.IsVisible).ToList();
        var each = shown.Count == 0 ? 0 : (size.Width - Gap * (shown.Count - 1)) / shown.Count;
        double x = 0;
        foreach (var c in shown)
        {
            var w = Share ? each : c.DesiredSize.Width;
            c.Arrange(new Rect(x, 0, w, size.Height));
            x += w + Gap;
        }
        return size;
    }
}
