using Avalonia;
using Avalonia.Controls;

namespace CraftPanel.App.Controls;

/// <summary>
/// just UI's Alert and Notice: an icon, what happened, what to do, and at the right end a button if one helps (the content).
/// Classes: <c>warn</c>, <c>bad</c>, <c>ok</c>, <c>info</c>; none is a neutral remark. The same as <c>CPBanner</c> in the Mac app.
/// </summary>
public class Banner : ContentControl
{
    public static readonly StyledProperty<string?> IconProperty = AvaloniaProperty.Register<Banner, string?>(nameof(Icon), "info");
    public static readonly StyledProperty<string?> TitleProperty = AvaloniaProperty.Register<Banner, string?>(nameof(Title));
    public static readonly StyledProperty<string?> MessageProperty = AvaloniaProperty.Register<Banner, string?>(nameof(Message));
    public string? Icon { get => GetValue(IconProperty); set => SetValue(IconProperty, value); }
    public string? Title { get => GetValue(TitleProperty); set => SetValue(TitleProperty, value); }
    public string? Message { get => GetValue(MessageProperty); set => SetValue(MessageProperty, value); }
    protected override Type StyleKeyOverride => typeof(Banner);
}
