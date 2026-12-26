using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.Metadata;
using Avalonia.Data;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Layout;
using Avalonia.VisualTree;

namespace CraftPanel.App.Controls;

/// <summary>
/// A card to choose one from, inside a <see cref="Block"/>, which does the corners. Pressing Enter on it does nothing
/// here: in a window that asks step by step, Enter always means "on to the next step". Space or a click chooses.
/// </summary>
[PseudoClasses(":on")]
public class ChoiceCard : Button
{
    public static readonly StyledProperty<bool> OnProperty = AvaloniaProperty.Register<ChoiceCard, bool>(nameof(On));
    /// <summary>This is the one that is chosen.</summary>
    public bool On { get => GetValue(OnProperty); set => SetValue(OnProperty, value); }
    protected override Type StyleKeyOverride => typeof(ChoiceCard);

    /// <summary>
    /// The second click of a double click, here or on a row of a <see cref="PickList"/>. Avalonia's own DoubleTapped only
    /// comes when both clicks hit the very same piece of the picture, and choosing a card changes the pieces under the mouse.
    /// </summary>
    public static readonly RoutedEvent<RoutedEventArgs> TwiceEvent = RoutedEvent.Register<ChoiceCard, RoutedEventArgs>("Twice", RoutingStrategies.Bubble);
    int _clicks;
    protected override void OnPointerPressed(PointerPressedEventArgs e) { _clicks = e.ClickCount; base.OnPointerPressed(e); }
    protected override void OnClick() { base.OnClick(); if (_clicks == 2) RaiseEvent(new RoutedEventArgs(TwiceEvent)); }
    protected override void OnPointerReleased(PointerReleasedEventArgs e) { base.OnPointerReleased(e); _clicks = 0; }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property != OnProperty) return;
        PseudoClasses.Set(":on", On);
        AutomationProperties.SetItemStatus(this, On ? "Selected" : null);
        this.FindAncestorOfType<Block>()?.Round();
    }

    protected override void OnKeyDown(KeyEventArgs e) { if (e.Key != Key.Enter) base.OnKeyDown(e); }

    /// <summary>
    /// Scrolls into sight when the keyboard comes here. The scroll viewer around it has BringIntoViewOnFocusChange off:
    /// that would also scroll on a click, and the second click of a double click would hit something else.
    /// </summary>
    protected override void OnGotFocus(FocusChangedEventArgs e)
    {
        base.OnGotFocus(e);
        if (e.NavigationMethod is NavigationMethod.Tab or NavigationMethod.Directional) this.BringIntoView();
    }
}

/// <summary>
/// Rows to choose one from. Like <see cref="ChoiceCard"/> it leaves Enter to the window. <see cref="Chosen"/> is only ever
/// changed by the person: a list that gets new rows says "nothing is selected" for a moment, and that is no choice.
/// </summary>
public class PickList : ListBox
{
    public static readonly StyledProperty<object?> ChosenProperty = AvaloniaProperty.Register<PickList, object?>(nameof(Chosen), defaultBindingMode: BindingMode.TwoWay);
    public object? Chosen { get => GetValue(ChosenProperty); set => SetValue(ChosenProperty, value); }
    protected override Type StyleKeyOverride => typeof(ListBox);

    public PickList() => SelectionChanged += (_, _) => { if (SelectedItem is { } row && row != Chosen) SetCurrentValue(ChosenProperty, row); };

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if ((change.Property == ChosenProperty || change.Property == ItemsSourceProperty) && SelectedItem != Chosen) SelectedIndex = Chosen is null ? -1 : Items.IndexOf(Chosen);
    }

    protected override Control CreateContainerForItemOverride(object? item, int index, object? recycleKey) => new Row();
    protected override void OnKeyDown(KeyEventArgs e) { if (e.Key != Key.Enter) base.OnKeyDown(e); }

    sealed class Row : ListBoxItem
    {
        int _clicks;
        protected override Type StyleKeyOverride => typeof(ListBoxItem);
        protected override void OnPointerPressed(PointerPressedEventArgs e) { _clicks = e.GetCurrentPoint(this).Properties.IsLeftButtonPressed ? e.ClickCount : 0; base.OnPointerPressed(e); }
        protected override void OnPointerReleased(PointerReleasedEventArgs e) { base.OnPointerReleased(e); if (_clicks == 2 && new Rect(Bounds.Size).Contains(e.GetPosition(this))) RaiseEvent(new RoutedEventArgs(ChoiceCard.TwiceEvent)); _clicks = 0; }
        protected override void OnKeyDown(KeyEventArgs e) { if (e.Key != Key.Enter) base.OnKeyDown(e); }
    }
}

/// <summary>A box to tick that Enter leaves alone, so nobody agrees to something by pressing Enter once too often.</summary>
public class AgreeBox : CheckBox
{
    protected override Type StyleKeyOverride => typeof(CheckBox);
    protected override void OnKeyDown(KeyEventArgs e) { if (e.Key != Key.Enter) base.OnKeyDown(e); }
}

/// <summary>The dots of just UI's step bar: one for each step, and a long one for where you are.</summary>
public class StepDots : StackPanel
{
    public static readonly StyledProperty<int> CountProperty = AvaloniaProperty.Register<StepDots, int>(nameof(Count));
    public static readonly StyledProperty<int> AtProperty = AvaloniaProperty.Register<StepDots, int>(nameof(At));
    public int Count { get => GetValue(CountProperty); set => SetValue(CountProperty, value); }
    public int At { get => GetValue(AtProperty); set => SetValue(AtProperty, value); }

    public StepDots() { Orientation = Orientation.Horizontal; Spacing = 7; Height = 7; }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property != CountProperty && change.Property != AtProperty) return;
        while (Children.Count > Count) Children.RemoveAt(Children.Count - 1);
        while (Children.Count < Count) Children.Add(new Border { Classes = { "dot" } });
        for (var i = 0; i < Children.Count; i++)
        {
            Children[i].Width = i == At ? 22 : 7;
            Children[i].Opacity = i == At ? 1 : i < At ? .6 : .28;
        }
    }
}
