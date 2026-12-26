using Avalonia.Controls;
using CraftPanel.App.ViewModels;

namespace CraftPanel.App.Views;

public partial class AddServerWindow : Window
{
    public AddServerWindow() => InitializeComponent();

    public AddServerWindow(AddServerViewModel vm) : this()
    {
        DataContext = vm;
        vm.RequestClose += () => Avalonia.Threading.Dispatcher.UIThread.Post(Close);
    }
}
