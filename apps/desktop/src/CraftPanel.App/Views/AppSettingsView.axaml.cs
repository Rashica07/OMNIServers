using Avalonia.Controls;
using Avalonia.Data;
using CraftPanel.App.Controls;
using CraftPanel.App.ViewModels;
using CraftPanel.Core;

namespace CraftPanel.App.Views;

public partial class AppSettingsView : UserControl
{
    public AppSettingsView()
    {
        InitializeComponent();
        SizeChanged += (_, e) => Fit(e.NewSize.Width);
        DataContextChanged += (_, _) => Attach();
    }

    AppSettingsViewModel? _vm;
    bool _names = true;

    /// <summary>One row for each tab, the same rows as beside a server's page.</summary>
    void Attach()
    {
        _vm = DataContext as AppSettingsViewModel;
        Pages.Children.Clear();
        if (_vm is null) return;
        foreach (var tab in _vm.Tabs)
        {
            var row = new SideRow { Text = tab.Label, Icon = tab.Icon, Command = tab.SelectCommand, DataContext = tab, Classes = { "page" } };
            row.Bind(SideRow.OnProperty, new Binding(nameof(SettingsTabItem.IsActive)));
            ToolTip.SetTip(row, tab.Label);
            Pages.Children.Add(row);
        }
        Names();
        if (Bounds.Width > 0) Fit(Bounds.Width);
    }

    /// <summary>The rule of the server page: names while the page itself keeps enough room.</summary>
    void Fit(double width)
    {
        _names = ServerPage.LayoutFor(width, false).RailNames;
        Rail.Width = _names ? ServerPage.RailWide : ServerPage.RailNarrow;
        Names();
    }

    void Names() { foreach (var row in Pages.Children.OfType<SideRow>()) row.Classes.Set("rail", !_names); }
}
