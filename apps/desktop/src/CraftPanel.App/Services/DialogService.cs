using System.Diagnostics;
using Avalonia.Controls;
using Avalonia.Input.Platform;
using Avalonia.Platform.Storage;
using CraftPanel.App.Controls;
using CraftPanel.App.Views;
using CraftPanel.Core;
using CraftPanel.Core.Network;

namespace CraftPanel.App.Services;

/// <summary>Window-backed dialogs. Small ones are built in code; the wizards are real windows (see Views).</summary>
public sealed class DialogService(Window owner) : IDialogService
{
    /// <summary>The window that is in front of the others. A question belongs to it, or it would open behind it.</summary>
    Window Front
    {
        get
        {
            var w = owner;
            while (w.OwnedWindows.LastOrDefault(o => o.IsVisible && o is not Views.HelpWindow) is { } above) w = above;
            return w;
        }
    }

    public async Task<string?> PickFolderAsync(string title)
    {
        var r = await Front.StorageProvider.OpenFolderPickerAsync(new FolderPickerOpenOptions { Title = title, AllowMultiple = false });
        return r.Count > 0 ? r[0].TryGetLocalPath() : null;
    }

    public async Task<IReadOnlyList<string>> PickFilesAsync(string title, bool multiple = false)
    {
        var r = await Front.StorageProvider.OpenFilePickerAsync(new FilePickerOpenOptions { Title = title, AllowMultiple = multiple });
        return r.Select(f => f.TryGetLocalPath()).Where(p => p is not null).Cast<string>().ToList();
    }

    async Task<int> Ask(QuestionWindow w) { await w.ShowDialog(Front); return w.Given; }

    public async Task<bool> ConfirmAsync(string title, string message, string confirmText = "OK", bool danger = false, string? icon = null, string cancelText = "Cancel") =>
        // When it deletes something the keyboard starts on Cancel, so a quick Enter can't do harm.
        await Ask(new QuestionWindow(title, message, [new(cancelText), new(confirmText, danger ? "danger" : "primary")], cancel: 0, first: danger ? 0 : 1, icon ?? (danger ? "trash" : null), bad: danger)) == 1;

    public async Task<int> ChooseAsync(string title, string message, params string[] buttons)
    {
        var answers = buttons.Select((b, i) => new Answer(b, i == 0 ? "primary" : "")).ToList();
        if (answers.Count != 2) return await Ask(new QuestionWindow(title, message, answers, cancel: -1, first: 0));
        answers.Reverse();   // side by side, the main answer is on the right
        return await Ask(new QuestionWindow(title, message, answers, cancel: -1, first: 1)) is var i and >= 0 ? 1 - i : -1;
    }

    public async Task<PermissionRules.Reply> AskTunnelAsync(string server) => (PermissionRules.Reply)await Ask(TunnelQuestion(server));

    /// <summary>The question before a server is opened to the internet. The answers are in the order of <see cref="PermissionRules.Reply"/>.</summary>
    public static QuestionWindow TunnelQuestion(string server) => new(PermissionRules.Title(server), PermissionRules.Message,
        [new("Allow", "primary"), new("Only this time"), new("Don’t allow")], cancel: 2, first: 2, "globe", fromApp: true);

    public async Task<bool> AskDownloadAsync(bool java) => await Ask(DownloadQuestion(java)) == 1;

    /// <summary>The question before the first server is downloaded.</summary>
    public static QuestionWindow DownloadQuestion(bool java) => new(CreatePermission.Title, CreatePermission.Message(java),
        [new("Don’t allow"), new("Allow", "primary")], cancel: 0, first: 0, "download", fromApp: true);

    public async Task<bool> AskPortAsync(int port) => await Ask(PortQuestion(port)) == 1;

    /// <summary>The question before a port is opened on the router.</summary>
    public static QuestionWindow PortQuestion(int port) => new(Core.Network.PortPermission.Title(port), Core.Network.PortPermission.Message,
        [new("Don’t allow"), new("Allow", "primary")], cancel: 0, first: 0, "globe", fromApp: true);

    public async Task ShowMessageAsync(string title, string message) => await Ask(new QuestionWindow(title, message, [new("OK", "primary")], cancel: 0, first: 0));

    public async Task<string?> PromptAsync(string title, string label, string? initial = null, string confirmText = "OK", bool secret = false)
    {
        var (w, box) = Prompt(title, label, initial, confirmText, secret);
        return await Ask(w) == 1 ? box.Text!.Trim() : null;
    }

    public static (QuestionWindow Window, TextBox Box) Prompt(string title, string label, string? initial, string confirmText, bool secret)
    {
        var box = new TextBox { Text = initial ?? "", PasswordChar = secret ? '•' : '\0' };
        var w = new QuestionWindow(title, "", [new("Cancel"), new(confirmText, "primary")], cancel: 0, first: 1, extra: new Field { Label = label, Content = box }, focus: box);
        void Check() => w.Buttons[1].IsEnabled = !string.IsNullOrWhiteSpace(box.Text);
        box.TextChanged += (_, _) => Check(); Check();
        return (w, box);
    }

    public async Task<int?> PickFromListAsync(string title, string message, IReadOnlyList<string> items, string confirmText = "Choose")
    {
        var list = new ListBox { ItemsSource = items, MaxHeight = 280, Classes = { "plain" } };
        var w = new QuestionWindow(title, message, [new("Cancel"), new(confirmText, "primary")], cancel: 0, first: 1, extra: list, focus: list);
        void Check() => w.Buttons[1].IsEnabled = list.SelectedIndex >= 0;
        list.SelectionChanged += (_, _) => Check(); Check();
        list.DoubleTapped += (_, _) => { if (list.SelectedIndex >= 0) w.Give(1); };
        return await Ask(w) == 1 ? list.SelectedIndex : null;
    }

    public void OpenFolder(string path)
    {
        try
        {
            if (OperatingSystem.IsWindows()) Process.Start(new ProcessStartInfo("explorer.exe", $"\"{path}\"") { UseShellExecute = true });
            else if (OperatingSystem.IsMacOS()) Process.Start("open", [path]);
            else Process.Start("xdg-open", [path]);
        }
        catch (Exception e) { ToastService.Shared.Error("Couldn't open the folder: " + e.Message); }
    }

    public void OpenUrl(string url)
    {
        try
        {
            if (!(url.StartsWith("https://") || url.StartsWith("http://"))) return;
            if (OperatingSystem.IsMacOS()) Process.Start("open", [url]);
            else Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
        }
        catch (Exception e) { ToastService.Shared.Error("Couldn't open the link: " + e.Message); }
    }

    public void CopyText(string text) => _ = owner.Clipboard?.SetTextAsync(text);
    public async Task<string?> ReadClipboardAsync() => owner.Clipboard is { } c ? await c.TryGetTextAsync() : null;

    public async Task<Guid?> ShowCreateWizardAsync(WizardMode mode)
    {
        var vm = new ViewModels.CreateWizardViewModel(mode);
        var window = new Views.CreateWizardWindow(vm);
        window.FitTo(owner);
        await window.ShowDialog(owner);
        return vm.CreatedId;
    }
    public async Task ShowNbtEditorAsync(string path, string title, bool serverRunning) => await new Views.NbtEditorWindow(new ViewModels.NbtEditorViewModel(path, title, serverRunning)).ShowDialog(owner);
    static Views.HelpWindow? _help;
    public void ShowHelp(string pageId, bool tour, Action<Core.Help.HelpAction> act)
    {
        var vm = new ViewModels.HelpViewModel(pageId, tour, act);
        if (_help is { } open) { open.DataContext = vm; vm.RequestClose += () => Avalonia.Threading.Dispatcher.UIThread.Post(open.Close); open.Activate(); return; }
        _help = new Views.HelpWindow(vm);
        _help.Closed += (_, _) => { _help = null; if (!AppServices.Settings.HelpTourDone) { AppServices.Settings.HelpTourDone = true; AppServices.Settings.Save(); } };
        _help.Show(owner);
    }

    public async Task ShowReportAsync(string? error = null) => await new Views.ReportWindow(new ViewModels.ReportViewModel(error)).ShowDialog(owner);
    public async Task ShowChangeVersionAsync(ServerRecord server) => await new Views.ChangeVersionWindow(new ViewModels.ChangeVersionViewModel(server)).ShowDialog(owner);

    public async Task<ViewModels.AddedServer?> ShowAddServerAsync(string folder)
    {
        var vm = new ViewModels.AddServerViewModel(folder);
        await new Views.AddServerWindow(vm).ShowDialog(owner);
        return vm.Added;
    }

    public async Task<Guid?> ShowMoveToOmniHostAsync(ServerRecord server)
    {
        var vm = new ViewModels.MoveToOmniHostViewModel(server, () => AppServices.Processes.IsRunning(server.Id));
        await new Views.MoveToOmniHostWindow(vm).ShowDialog(owner);
        return vm.CreatedId;
    }
}
