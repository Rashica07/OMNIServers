using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.VisualTree;

namespace CraftPanel.App.Controls;

/// <summary>A label above a control, with an optional hint below.</summary>
[Avalonia.Controls.Metadata.PseudoClasses(":wrong")]
public class Field : ContentControl
{
    public static readonly StyledProperty<string?> LabelProperty = AvaloniaProperty.Register<Field, string?>(nameof(Label));
    public static readonly StyledProperty<string?> HintProperty = AvaloniaProperty.Register<Field, string?>(nameof(Hint));
    public string? Label { get => GetValue(LabelProperty); set => SetValue(LabelProperty, value); }
    public static readonly StyledProperty<string?> ErrorProperty = AvaloniaProperty.Register<Field, string?>(nameof(Error));
    public string? Hint { get => GetValue(HintProperty); set => SetValue(HintProperty, value); }
    /// <summary>What is wrong with what was typed. Stands where the hint was, and the box turns red.</summary>
    public string? Error { get => GetValue(ErrorProperty); set => SetValue(ErrorProperty, value); }
    protected override Type StyleKeyOverride => typeof(Field);

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == ErrorProperty || change.Property == ContentProperty)
        {
            var wrong = !string.IsNullOrEmpty(Error);
            PseudoClasses.Set(":wrong", wrong);
            if (Content is TextBox box) { box.Classes.Set("invalid", wrong); AutomationProperties.SetHelpText(box, Error); }
        }
        if (change.Property == LabelProperty || change.Property == ContentProperty) Spoken.Name(Content as Control, Label);
    }
}

/// <summary>Screen readers read a control's own name, not the text beside it, so the label is given to the control too.</summary>
static class Spoken
{
    public static void Name(Control? c, string? words)
    {
        if (c is Panel p) c = p.Children.OfType<Control>().FirstOrDefault(x => x is Avalonia.Controls.Primitives.TemplatedControl and not Button || x is Switch);
        if (c is not null && !string.IsNullOrEmpty(words) && c is not TextBlock) AutomationProperties.SetName(c, words);
    }
}

/// <summary>A titled card (icon, title, description) holding a form or a list.</summary>
public class Card : ContentControl
{
    public static readonly StyledProperty<string?> TitleProperty = AvaloniaProperty.Register<Card, string?>(nameof(Title));
    public static readonly StyledProperty<string?> DescriptionProperty = AvaloniaProperty.Register<Card, string?>(nameof(Description));
    public static readonly StyledProperty<string?> IconProperty = AvaloniaProperty.Register<Card, string?>(nameof(Icon));
    public static readonly StyledProperty<object?> ActionsProperty = AvaloniaProperty.Register<Card, object?>(nameof(Actions));
    public string? Title { get => GetValue(TitleProperty); set => SetValue(TitleProperty, value); }
    public string? Description { get => GetValue(DescriptionProperty); set => SetValue(DescriptionProperty, value); }
    public string? Icon { get => GetValue(IconProperty); set => SetValue(IconProperty, value); }
    public object? Actions { get => GetValue(ActionsProperty); set => SetValue(ActionsProperty, value); }
    protected override Type StyleKeyOverride => typeof(Card);
}

/// <summary>
/// A row with a title and hint on the left and a control (switch, number, button) on the right. When the control is a
/// <see cref="Switch"/>, the whole row flips it, so there is no small target to hit. The same as <c>CPSwitchRow</c> in the Mac app.
/// </summary>
public class SettingRow : ContentControl
{
    public static readonly StyledProperty<string?> TitleProperty = AvaloniaProperty.Register<SettingRow, string?>(nameof(Title));
    public static readonly StyledProperty<string?> HintProperty = AvaloniaProperty.Register<SettingRow, string?>(nameof(Hint));
    public string? Title { get => GetValue(TitleProperty); set => SetValue(TitleProperty, value); }
    public string? Hint { get => GetValue(HintProperty); set => SetValue(HintProperty, value); }
    protected override Type StyleKeyOverride => typeof(SettingRow);

    Switch? Flips => Content as Switch ?? (Content as Panel)?.Children.OfType<Switch>().FirstOrDefault();

    Switch? _watched;
    /// <summary>A switch that can't be used fades its words with it.</summary>
    void OnSwitchChanged(object? sender, AvaloniaPropertyChangedEventArgs e) { if (e.Property == IsEffectivelyEnabledProperty) PseudoClasses.Set(":off", !_watched!.IsEffectivelyEnabled); }

    public SettingRow()
    {
        Tapped += (_, e) =>
        {
            // A tap on the control itself (the switch, or a field beside it) is already dealt with.
            if (Flips is not { IsEffectivelyEnabled: true, IsEffectivelyVisible: true } s || e.Source is not Visual v || (Content as Visual)?.IsVisualAncestorOf(v) == true || v == Content) return;
            s.SetCurrentValue(Avalonia.Controls.Primitives.ToggleButton.IsCheckedProperty, s.IsChecked != true);
            e.Handled = true;
        };
    }

    /// <summary>Nothing on screen above it in its card, so it needs no line to set it apart.</summary>
    static bool IsFirst(Control c) => c.Parent is not StackPanel p || p.Children.TakeWhile(x => x != c).All(x => !x.IsVisible) && IsFirst(p);

    protected override Size MeasureOverride(Size room)
    {
        PseudoClasses.Set(":first", IsFirst(this));
        return base.MeasureOverride(room);
    }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == TitleProperty || change.Property == ContentProperty) Spoken.Name(Flips ?? Content as Control, Title);
        if (change.Property != ContentProperty) return;
        if (_watched is not null) _watched.PropertyChanged -= OnSwitchChanged;
        _watched = Flips;
        if (_watched is not null) { _watched.PropertyChanged += OnSwitchChanged; PseudoClasses.Set(":off", !_watched.IsEffectivelyEnabled); }
    }

    // The ring goes round the whole row, because the whole row is the switch.
    protected override void OnGotFocus(FocusChangedEventArgs e)
    {
        base.OnGotFocus(e);
        PseudoClasses.Set(":keyboard", e.Source is Switch && e.NavigationMethod is (NavigationMethod.Tab or NavigationMethod.Directional));
    }

    protected override void OnLostFocus(FocusChangedEventArgs e)
    {
        base.OnLostFocus(e);
        PseudoClasses.Set(":keyboard", false);
    }
}
