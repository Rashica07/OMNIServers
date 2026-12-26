using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.VisualTree;
using CraftPanel.App.ViewModels;

namespace CraftPanel.App.Views;

public partial class OverviewView : UserControl
{
    public OverviewView()
    {
        InitializeComponent();
        SizeChanged += (_, _) => Room();
        Bar.PropertyChanged += (_, e) => { if (e.Property == ContentControl.ContentProperty) Room(); };
    }

    /// <summary>Less air around the page in a narrow window, and room under the last card for the bar.</summary>
    void Room()
    {
        var side = Bounds.Width < 700 ? 24 : 32;
        Page.Margin = new Thickness(side, side, side, side + (Bar.Content is null ? 0 : 60));
    }

    void OnCardTapped(object? sender, TappedEventArgs e)
    {
        // Its buttons, its box and the address (which can be selected) have their own use.
        if (e.Source is not Visual v || v.FindAncestorOfType<Button>(true) is not null || v.FindAncestorOfType<SelectableTextBlock>(true) is not null) return;
        if (sender is Control { DataContext: ServerItemViewModel server } && DataContext is OverviewViewModel page) page.OpenCommand.Execute(server);
    }
}
