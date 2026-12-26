using Avalonia.Controls;
using Avalonia.Threading;
using CraftPanel.App.ViewModels;

namespace CraftPanel.App.Views;

public partial class MoveToOmniHostWindow : Window
{
    public MoveToOmniHostWindow() => InitializeComponent();

    public MoveToOmniHostWindow(MoveToOmniHostViewModel vm) : this()
    {
        DataContext = vm;
        vm.RequestClose += () => Dispatcher.UIThread.Post(Close);
        // half way through a copy it stays: it closes when the new server is made
        Closing += (_, e) => { if (vm.Busy && e.CloseReason == WindowCloseReason.WindowClosing) e.Cancel = true; };
        // the Java server can be stopped from the main window while this one is open
        var watch = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        watch.Tick += (_, _) => vm.RefreshRunning();
        Opened += (_, _) => watch.Start();
        Closed += (_, _) => watch.Stop();
    }
}
