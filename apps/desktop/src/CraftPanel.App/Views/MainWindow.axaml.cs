using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.VisualTree;
using Avalonia.Platform.Storage;
using CraftPanel.Core;
using CraftPanel.Core.Adapters;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;

namespace CraftPanel.App.Views;

public partial class MainWindow : Window
{
    public MainWindow()
    {
        InitializeComponent();
        DataContext = new MainViewModel();
        Dialogs.Current = new DialogService(this);
        Ui.Error = e => ToastService.Shared.Error(e.Message);
        PlayerNotifier.IsAppActive = () => IsActive;
        void ApplyWidth() => Side.Width = AppServices.Settings.SidebarCollapsed ? 76 : 250;
        ApplyWidth();
        if (DataContext is MainViewModel main) main.PropertyChanged += (_, e) => { if (e.PropertyName == nameof(MainViewModel.SidebarCollapsed)) ApplyWidth(); };
        // Drop a server folder anywhere on the window to add it.
        DragDrop.SetAllowDrop(this, true);
        AddHandler(DragDrop.DragOverEvent, (_, e) => e.DragEffects = DroppedFolder(e) is not null ? DragDropEffects.Copy : DragDropEffects.None);
        AddHandler(DragDrop.DropEvent, OnDropFolder);
        AddHandler(PointerPressedEvent, OnServerPressed, RoutingStrategies.Tunnel);
    }

    static string? DroppedFolder(DragEventArgs e) =>
        (e.DataTransfer.TryGetFiles() ?? []).Select(f => f.TryGetLocalPath()).FirstOrDefault(p => p is not null && Directory.Exists(p));

    async void OnDropFolder(object? sender, DragEventArgs e)
    {
        if (DroppedFolder(e) is not { } folder || DataContext is not MainViewModel vm) { ToastService.Shared.Error("Drop the server's folder here, not a file."); return; }
        e.Handled = true;
        await vm.AddFolderAsync(folder);
    }

    static ServerItemViewModel? Item(object? sender) => (sender as Control)?.DataContext as ServerItemViewModel;

    /// <summary>Opens the menu of the server that was right-clicked, or of the chosen one with the menu key.</summary>
    void OnServerMenu(object? sender, ContextRequestedEventArgs e)
    {
        if ((e.Source as Visual)?.FindAncestorOfType<ListBoxItem>(true) is not { DataContext: ServerItemViewModel item } row
            || !this.TryFindResource("ServerMenu", out var found) || found is not ContextMenu menu) return;
        menu.DataContext = item;
        menu.Open(row);
        e.Handled = true;
    }

    /// <summary>A list chooses a row on a right click too, which would open the server behind its menu.</summary>
    static void OnServerPressed(object? sender, PointerPressedEventArgs e)
    {
        if ((e.Source as Visual)?.FindAncestorOfType<ListBox>(true)?.Classes.Contains("servers") == true && e.GetCurrentPoint(null).Properties.IsRightButtonPressed) e.Handled = true;
    }

    void OnServerMenuOpen(object? s, RoutedEventArgs e) { if (Item(s) is { } i) (DataContext as MainViewModel)?.Open(i.Id); }
    async void OnServerMenuMove(object? s, RoutedEventArgs e)
    {
        if (Item(s) is { } i && await ServerActions.MoveToOmniHostAsync(i.Record) is { } made && DataContext is MainViewModel main) main.Open(made);
    }
    void OnServerMenuFolder(object? s, RoutedEventArgs e) { if (Item(s) is { } i) Dialogs.Current.OpenFolder(i.Record.Path); }
    void OnServerMenuCopyPath(object? s, RoutedEventArgs e) { if (Item(s) is { } i) { Dialogs.Current.CopyText(i.Record.Path); ToastService.Shared.Show("Copied", i.Record.Path, "check-circle", "ok"); } }
    async void OnServerMenuRemove(object? s, RoutedEventArgs e)
    {
        if (Item(s) is not { } i) return;
        if (!await Dialogs.Current.ConfirmAsync($"Remove {i.Name}?", "The server disappears from OMNIServers but its folder and world stay exactly where they are. You can add it again any time.", "Remove", true)) return;
        AppServices.Store.Remove(i.Id);
    }
}
