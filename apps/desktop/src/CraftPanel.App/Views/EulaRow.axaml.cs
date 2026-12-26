using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Data;
using CraftPanel.Core;

namespace CraftPanel.App.Views;

/// <summary>
/// The box to accept Minecraft's licence, with the licence one press away. The link is beside the box and not in it, so
/// opening the licence never ticks it. The same as <c>EulaRow</c> in the Mac app.
/// </summary>
public partial class EulaRow : UserControl
{
    public static readonly StyledProperty<bool> AcceptedProperty = AvaloniaProperty.Register<EulaRow, bool>(nameof(Accepted), defaultBindingMode: BindingMode.TwoWay);
    public bool Accepted { get => GetValue(AcceptedProperty); set => SetValue(AcceptedProperty, value); }

    public EulaRow()
    {
        InitializeComponent();
        AutomationProperties.SetName(Box, $"{CreateFlow.EulaText}. {CreateFlow.EulaHint}");
        Box.IsCheckedChanged += (_, _) => SetCurrentValue(AcceptedProperty, Box.IsChecked == true);
        Read.Click += (_, _) => Services.Dialogs.Current.OpenUrl(Eula.Url);
    }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == AcceptedProperty) Box.IsChecked = Accepted;
    }
}
