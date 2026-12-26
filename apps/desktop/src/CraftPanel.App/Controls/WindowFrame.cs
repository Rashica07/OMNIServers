using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Interactivity;

namespace CraftPanel.App.Controls;

/// <summary>
/// One window that hangs from the main one: a title and one line, what it is about (scrolls when that is more than a window
/// should be), what went wrong, then Cancel and the verb side by side. Esc closes. While it works, the verb turns and
/// nothing closes it. The same as <c>CPWindow</c> in the Mac app.
/// </summary>
public class WindowFrame : ContentControl
{
    public static readonly StyledProperty<string?> HeadingProperty = AvaloniaProperty.Register<WindowFrame, string?>(nameof(Heading));
    public static readonly StyledProperty<string?> LineProperty = AvaloniaProperty.Register<WindowFrame, string?>(nameof(Line));
    public static readonly StyledProperty<string?> ErrorProperty = AvaloniaProperty.Register<WindowFrame, string?>(nameof(Error));
    public static readonly StyledProperty<string?> VerbProperty = AvaloniaProperty.Register<WindowFrame, string?>(nameof(Verb));
    public static readonly StyledProperty<System.Windows.Input.ICommand?> VerbCommandProperty = AvaloniaProperty.Register<WindowFrame, System.Windows.Input.ICommand?>(nameof(VerbCommand));
    public static readonly StyledProperty<bool> BusyProperty = AvaloniaProperty.Register<WindowFrame, bool>(nameof(Busy));

    public string? Heading { get => GetValue(HeadingProperty); set => SetValue(HeadingProperty, value); }
    public string? Line { get => GetValue(LineProperty); set => SetValue(LineProperty, value); }
    public string? Error { get => GetValue(ErrorProperty); set => SetValue(ErrorProperty, value); }
    /// <summary>The main button. Null or empty: there is nothing to do here but close.</summary>
    public string? Verb { get => GetValue(VerbProperty); set => SetValue(VerbProperty, value); }
    public System.Windows.Input.ICommand? VerbCommand { get => GetValue(VerbCommandProperty); set => SetValue(VerbCommandProperty, value); }
    public bool Busy { get => GetValue(BusyProperty); set => SetValue(BusyProperty, value); }
    protected override Type StyleKeyOverride => typeof(WindowFrame);

    Button? _cancel;

    /// <summary>The words of the other button.</summary>
    public static string CloseWord(string? verb) => string.IsNullOrEmpty(verb) ? "Close" : "Cancel";

    protected override void OnApplyTemplate(TemplateAppliedEventArgs e)
    {
        base.OnApplyTemplate(e);
        if (_cancel is not null) _cancel.Click -= Close;
        _cancel = e.NameScope.Find<Button>("PART_Cancel");
        if (_cancel is null) return;
        _cancel.Click += Close;
        _cancel.Content = CloseWord(Verb);
    }

    void Close(object? sender, RoutedEventArgs e) { if (!Busy) (TopLevel.GetTopLevel(this) as Window)?.Close(); }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == VerbProperty && _cancel is not null) _cancel.Content = CloseWord(Verb);
    }
}
