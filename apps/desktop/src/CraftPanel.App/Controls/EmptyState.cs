using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Shapes;
using Avalonia.Layout;
using Avalonia.Media;

namespace CraftPanel.App.Controls;

/// <summary>A dashed box: what goes here, and how to put it there. The same as <c>CPEmptyState</c> in the Mac app.</summary>
public class EmptyState : Panel
{
    public static readonly StyledProperty<string?> IconProperty = AvaloniaProperty.Register<EmptyState, string?>(nameof(Icon));
    public static readonly StyledProperty<string?> TitleProperty = AvaloniaProperty.Register<EmptyState, string?>(nameof(Title));
    public static readonly StyledProperty<string?> MessageProperty = AvaloniaProperty.Register<EmptyState, string?>(nameof(Message));
    public static readonly StyledProperty<bool> CompactProperty = AvaloniaProperty.Register<EmptyState, bool>(nameof(Compact));

    public static readonly StyledProperty<Control?> ActionProperty = AvaloniaProperty.Register<EmptyState, Control?>(nameof(Action));

    readonly Rectangle _box = new() { RadiusX = 24, RadiusY = 24, StrokeThickness = 1, StrokeDashArray = [6, 5] };
    readonly Icon _icon = new() { HorizontalAlignment = HorizontalAlignment.Center };
    readonly TextBlock _title = new() { Classes = { "h3" }, FontWeight = FontWeight.SemiBold, HorizontalAlignment = HorizontalAlignment.Center, TextAlignment = TextAlignment.Center, TextWrapping = TextWrapping.Wrap };
    readonly TextBlock _message = new() { Classes = { "faint" }, FontSize = 12, TextWrapping = TextWrapping.Wrap, TextAlignment = TextAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center, MaxWidth = 340, IsVisible = false };
    readonly StackPanel _words;

    public EmptyState()
    {
        VerticalAlignment = VerticalAlignment.Center;
        var app = Application.Current!;
        _box.Bind(Shape.StrokeProperty, app.GetResourceObservable("Cp.LineStrong"));
        _icon.Bind(Controls.Icon.ForegroundProperty, app.GetResourceObservable("Cp.InkFaint"));
        _words = new StackPanel { Children = { _icon, _title, _message } };
        Children.Add(_box);
        Children.Add(_words);
        Size();
    }

    public string? Icon { get => GetValue(IconProperty); set => SetValue(IconProperty, value); }
    public string? Title { get => GetValue(TitleProperty); set => SetValue(TitleProperty, value); }
    public string? Message { get => GetValue(MessageProperty); set => SetValue(MessageProperty, value); }
    /// <summary>One button that fills the emptiness.</summary>
    public Control? Action { get => GetValue(ActionProperty); set => SetValue(ActionProperty, value); }
    /// <summary>The low one, for inside a card.</summary>
    public bool Compact { get => GetValue(CompactProperty); set => SetValue(CompactProperty, value); }

    void Size()
    {
        _icon.Width = _icon.Height = Compact ? 20 : 26;
        _title.FontSize = Compact ? 14 : 16;
        _words.Spacing = Compact ? 8 : 12;
        _words.Margin = new Thickness(24, Compact ? 20 : 40);
    }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == IconProperty) _icon.Kind = Icon;
        else if (change.Property == TitleProperty) _title.Text = Title;
        else if (change.Property == MessageProperty) { _message.Text = Message; _message.IsVisible = !string.IsNullOrEmpty(Message); }
        else if (change.Property == CompactProperty) Size();
        else if (change.Property == ActionProperty)
        {
            if (change.OldValue is Control old) _words.Children.Remove(old);
            if (Action is { } a) { a.HorizontalAlignment = HorizontalAlignment.Center; _words.Children.Add(a); }
        }
    }
}
