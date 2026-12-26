using Avalonia.Controls;
using CraftPanel.App.ViewModels;

namespace CraftPanel.App.Views;

public partial class ChangeVersionWindow : Window
{
    public ChangeVersionWindow() => InitializeComponent();

    public ChangeVersionWindow(ChangeVersionViewModel vm) : this()
    {
        DataContext = vm;
        vm.RequestClose += () => Avalonia.Threading.Dispatcher.UIThread.Post(Close);
        // half way through, the jar is being replaced: it closes when that is done
        Closing += (_, e) => { if (vm.Busy && e.CloseReason == WindowCloseReason.WindowClosing) e.Cancel = true; };
    }
}
