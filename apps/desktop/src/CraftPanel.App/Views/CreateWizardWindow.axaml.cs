using Avalonia.Controls;
using Avalonia.Input;
using CraftPanel.App.Controls;
using CraftPanel.App.ViewModels;

namespace CraftPanel.App.Views;

/// <summary>The "New server" window. It only draws <see cref="CreateWizardViewModel"/>; the choices and words are in <c>CreateFlow</c>.</summary>
public partial class CreateWizardWindow : Window
{
    readonly CreateWizardViewModel _vm;

    public CreateWizardWindow() : this(new CreateWizardViewModel(Services.WizardMode.Custom)) { }

    public CreateWizardWindow(CreateWizardViewModel vm)
    {
        _vm = vm;
        InitializeComponent();
        DataContext = vm;
        vm.RequestClose += () => Avalonia.Threading.Dispatcher.UIThread.Post(Close);
        PackSearch.KeyDown += (_, e) => { if (e.Key == Key.Enter) { vm.SearchPacksCommand.Execute(null); e.Handled = true; } };
        // One click chooses, a double click also goes on.
        AddHandler(ChoiceCard.TwiceEvent, (_, _) => vm.NextCommand.Execute(null));
        Closing += (_, _) => vm.Cancel();
    }

    /// <summary>720 high, and lower on a small screen. The same rule as on the Mac.</summary>
    public static double HeightFor(double screen) => Math.Min(720, Math.Max(520, screen - 80));

    /// <summary>Sized for the screen <paramref name="owner"/> is on.</summary>
    public void FitTo(Window owner)
    {
        if ((owner.Screens.ScreenFromWindow(owner) ?? owner.Screens.Primary) is { } s) Height = HeightFor(s.WorkingArea.Height / s.Scaling);
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        base.OnKeyDown(e);
        if (e is { Handled: false, Key: Key.Escape }) { _vm.CloseCommand.Execute(null); e.Handled = true; }
    }
}
