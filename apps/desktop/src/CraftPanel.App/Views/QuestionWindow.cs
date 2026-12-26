using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using CraftPanel.App.Controls;

namespace CraftPanel.App.Views;

/// <summary>One answer in a <see cref="QuestionWindow"/>. <paramref name="Class"/> is a button class: "primary", "danger" or "" for the normal one.</summary>
public sealed record Answer(string Text, string Class = "");

/// <summary>
/// The justOS question window: an icon, one question, a short explanation, and the answers. Two answers share the row;
/// three are stacked. The same as <c>CPDialog</c> in the Mac app.
///
/// Tab and the arrows move between the answers, Enter and Space press, and Esc or closing the window is always the careful answer.
/// </summary>
public sealed class QuestionWindow : Window
{
    readonly int _cancel, _first;
    readonly Control? _focus;

    /// <summary>The index of the answer that was given.</summary>
    public int Given { get; private set; }
    public IReadOnlyList<Button> Buttons { get; }

    /// <param name="cancel">The careful answer: where Esc and closing the window go. -1 when that is no answer at all.</param>
    /// <param name="first">Where the keyboard starts, and so what Enter does.</param>
    /// <param name="fromApp">The app's own icon with <paramref name="icon"/> as a small badge: the app itself is asking for a permission.</param>
    /// <param name="extra">A field or list under the text. The window is then left-aligned, like a small form.</param>
    /// <param name="focus">The part of <paramref name="extra"/> the keyboard starts in.</param>
    public QuestionWindow(string title, string message, IReadOnlyList<Answer> answers, int cancel, int first, string? icon = null, bool fromApp = false, bool bad = false, Control? extra = null, Control? focus = null)
    {
        _cancel = cancel; _first = first; _focus = focus; Given = cancel;
        var stacked = answers.Count > 2;
        Title = "OMNIServers"; Width = stacked ? 360 : 400; SizeToContent = SizeToContent.Height; MaxHeight = 640;
        CanResize = false; CanMinimize = false; ShowInTaskbar = false; WindowStartupLocation = WindowStartupLocation.CenterOwner;

        var form = extra is not null;
        // A list of things reads badly when it is centred.
        var side = form || message.Contains('\n') ? HorizontalAlignment.Left : HorizontalAlignment.Center;
        var text = side == HorizontalAlignment.Left ? TextAlignment.Left : TextAlignment.Center;

        var body = new StackPanel();
        if (icon is not null) { var p = Picture(icon, fromApp, bad); p.HorizontalAlignment = side; p.Margin = new Thickness(0, 0, 0, 16); body.Children.Add(p); }
        body.Children.Add(new TextBlock { Text = title, FontSize = 17, FontWeight = FontWeight.Bold, TextWrapping = TextWrapping.Wrap, TextAlignment = text, HorizontalAlignment = side });
        if (message.Length > 0) body.Children.Add(new TextBlock { Text = message, Classes = { "dim" }, FontSize = 13, LineHeight = 19, TextWrapping = TextWrapping.Wrap, TextAlignment = text, HorizontalAlignment = side, Margin = new Thickness(0, 8, 0, 0) });
        if (extra is not null) { extra.Margin = new Thickness(0, 16, 0, 0); body.Children.Add(extra); }

        Buttons = answers.Select((a, i) =>
        {
            var b = new Button { Content = a.Text, HorizontalAlignment = HorizontalAlignment.Stretch };
            if (a.Class.Length > 0) b.Classes.Add(a.Class);
            b.Click += (_, _) => Give(i);
            return b;
        }).ToList();
        Panel row = stacked ? new StackPanel { Spacing = 10 } : new Grid { ColumnSpacing = 10, ColumnDefinitions = new ColumnDefinitions(string.Join(',', answers.Select(_ => "*"))) };
        for (var i = 0; i < Buttons.Count; i++) { if (!stacked) Grid.SetColumn(Buttons[i], i); row.Children.Add(Buttons[i]); }
        row.Margin = new Thickness(24, 20, 24, 24);

        // The answers stay in sight however long the text is.
        var all = new DockPanel();
        DockPanel.SetDock(row, Dock.Bottom);
        body.Margin = new Thickness(24, 24, 24, 0);
        all.Children.Add(row); all.Children.Add(new ScrollViewer { Content = body });
        Content = all;
        AddHandler(KeyDownEvent, OnKey, RoutingStrategies.Tunnel);
    }

    protected override void OnOpened(EventArgs e)
    {
        base.OnOpened(e);
        if (_focus is null) Buttons[_first].Focus(NavigationMethod.Tab);   // "by keyboard", so the ring shows what Enter will do
        else { _focus.Focus(); (_focus as TextBox)?.SelectAll(); }
    }

    public void Give(int answer) { Given = answer; Close(); }

    void OnKey(object? sender, KeyEventArgs e)
    {
        var at = Buttons.ToList().FindIndex(b => b.IsFocused);
        var by = e.Key switch { Key.Left or Key.Up => -1, Key.Right or Key.Down => 1, _ => 0 };
        if (e.Key == Key.Escape) Give(_cancel);
        else if (e.Key == Key.Enter && at < 0 && Buttons[_first].IsEffectivelyEnabled) Give(_first);
        else if (by != 0 && at >= 0) Buttons[(at + by + Buttons.Count) % Buttons.Count].Focus(NavigationMethod.Directional);
        else return;
        e.Handled = true;
    }

    static Control Picture(string icon, bool fromApp, bool bad)
    {
        var app = Application.Current!;
        var glyph = new Controls.Icon { Kind = icon, Width = 30, Height = 30 };
        glyph.Bind(Controls.Icon.ForegroundProperty, app.GetResourceObservable(fromApp ? "Cp.Solid" : bad ? "Cp.BadSoft" : "Cp.InkDim"));
        if (!fromApp) return glyph;
        glyph.Width = glyph.Height = 15; glyph.StrokeWidth = 2.6;
        var badge = new Border { Width = 28, Height = 28, CornerRadius = new CornerRadius(14), BorderThickness = new Thickness(2), Child = glyph, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom };
        badge.Bind(Border.BackgroundProperty, app.GetResourceObservable("Cp.Ink"));
        badge.Bind(Border.BorderBrushProperty, app.GetResourceObservable("Cp.Solid"));
        return new Panel
        {
            Width = 78, Height = 78,
            Children =
            {
                new Image { Source = new Bitmap(AssetLoader.Open(new Uri("avares://CraftPanel/Assets/icon.png"))), Width = 72, Height = 72, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top },
                badge,
            },
        };
    }
}
