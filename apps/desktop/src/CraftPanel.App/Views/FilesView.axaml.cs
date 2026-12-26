using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using CraftPanel.App.ViewModels;

namespace CraftPanel.App.Views;

public partial class FilesView : UserControl
{
    /// <summary>Below this there is no room for the list and the editor side by side.</summary>
    const double SideBySide = 760;
    readonly Grid _browser;
    readonly Border _editor;

    public FilesView()
    {
        InitializeComponent();
        _browser = this.FindControl<Grid>("Browser")!;
        _editor = this.FindControl<Border>("Editor")!;
        SizeChanged += (_, _) => Fit();
        _editor.PropertyChanged += (_, e) => { if (e.Property == IsVisibleProperty) Fit(); };
    }

    /// <summary>On a small window the open file takes the whole page; closing it brings the list back.</summary>
    void Fit()
    {
        var narrow = Bounds.Width is > 0 and < SideBySide;
        Grid.SetColumn(_editor, narrow ? 0 : 1);
        Grid.SetColumnSpan(_editor, narrow ? 2 : 1);
        _editor.Width = narrow ? double.NaN : 440;
        _browser.IsVisible = !(narrow && _editor.IsVisible);
    }

    void OnDoubleTapped(object? sender, TappedEventArgs e)
    {
        if (DataContext is FilesViewModel vm && vm.Selected is { } row) vm.OpenCommand.Execute(row);
    }
}
