using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;

namespace CraftPanel.App.Controls;

/// <summary>just UI's SearchBar: icon, text, and a cross that clears it. Esc clears it too. Class <c>sm</c> is the low one for toolbars.</summary>
public class SearchBox : TextBox
{
    readonly Button _clear = new() { Classes = { "square", "clear" }, Content = new Icon { Kind = "x", Width = 10, Height = 10 }, IsVisible = false, Focusable = false, VerticalAlignment = VerticalAlignment.Center };

    public SearchBox()
    {
        var glass = new Icon { Kind = "search", VerticalAlignment = VerticalAlignment.Center, Classes = { "glass" } };
        Classes.Add("search");   // styles see this as a TextBox, so the class is what tells it apart
        InnerLeftContent = glass;
        InnerRightContent = _clear;
        ToolTip.SetTip(_clear, "Clear the search");
        AutomationProperties.SetName(_clear, "Clear the search");
        _clear.Click += (_, _) => { SetCurrentValue(TextProperty, ""); Focus(); };
    }

    protected override Type StyleKeyOverride => typeof(TextBox);

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == TextProperty && _clear is not null) _clear.IsVisible = !string.IsNullOrEmpty(Text);
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        if (e.Key == Key.Escape && !string.IsNullOrEmpty(Text)) { SetCurrentValue(TextProperty, ""); e.Handled = true; return; }
        base.OnKeyDown(e);
    }
}
