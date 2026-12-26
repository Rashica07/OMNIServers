using Avalonia.Controls;
using Avalonia.Input;
using CraftPanel.App.ViewModels;

namespace CraftPanel.App.Views;

public partial class ServerSettingsView : UserControl
{
    public ServerSettingsView()
    {
        InitializeComponent();
        var time = this.FindControl<TextBox>("RestartTime")!;
        time.LostFocus += (_, _) => (DataContext as ServerSettingsViewModel)?.FinishDailyRestartAt();
        time.KeyDown += (_, e) => { if (e.Key == Key.Enter) (DataContext as ServerSettingsViewModel)?.FinishDailyRestartAt(); };
    }
}
