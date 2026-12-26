using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.Core;

namespace CraftPanel.Tests;

/// <summary>A scripted stand-in for the window system: answers confirmations from a queue and records what was asked.</summary>
public sealed class FakeDialogs : IDialogService
{
    public Queue<bool> Confirms { get; } = new();
    public List<(string Title, string Message)> Asked { get; } = [];
    public List<string> OpenedFolders { get; } = [];
    public int? ListChoice { get; set; }
    public List<(string Page, bool Tour)> HelpShown { get; } = [];
    public List<string> Copied { get; } = [];
    public string? FolderToPick { get; set; }

    public Task<bool> ConfirmAsync(string title, string message, string confirmText = "OK", bool danger = false, string? icon = null, string cancelText = "Cancel")
    { Asked.Add((title, message)); return Task.FromResult(Confirms.Count > 0 && Confirms.Dequeue()); }
    public Queue<int> Choices { get; } = new();
    public Task<int> ChooseAsync(string title, string message, params string[] buttons)
    { Asked.Add((title, message)); return Task.FromResult(Choices.Count > 0 ? Choices.Dequeue() : -1); }
    public Queue<Core.Network.PermissionRules.Reply> TunnelReplies { get; } = new();
    public Task<Core.Network.PermissionRules.Reply> AskTunnelAsync(string server)
    { Asked.Add((Core.Network.PermissionRules.Title(server), Core.Network.PermissionRules.Message)); return Task.FromResult(TunnelReplies.Count > 0 ? TunnelReplies.Dequeue() : Core.Network.PermissionRules.Reply.Deny); }
    /// <summary>No answer prepared means "Don't allow".</summary>
    public Queue<bool> DownloadReplies { get; } = new();
    public Task<bool> AskDownloadAsync(bool java)
    { Asked.Add((CreatePermission.Title, CreatePermission.Message(java))); return Task.FromResult(DownloadReplies.Count > 0 && DownloadReplies.Dequeue()); }
    public Task<string?> PickFolderAsync(string title) => Task.FromResult(FolderToPick);
    public Task<IReadOnlyList<string>> PickFilesAsync(string title, bool multiple = false) => Task.FromResult<IReadOnlyList<string>>([]);
    public Task<string?> PromptAsync(string title, string label, string? initial = null, string confirmText = "OK", bool secret = false) => Task.FromResult<string?>(null);
    public Task ShowMessageAsync(string title, string message) { Asked.Add((title, message)); return Task.CompletedTask; }
    public void OpenFolder(string path) => OpenedFolders.Add(path);
    public List<string> OpenedUrls { get; } = [];
    public void OpenUrl(string url) => OpenedUrls.Add(url);
    public void CopyText(string text) => Copied.Add(text);
    public Task<string?> ReadClipboardAsync() => Task.FromResult<string?>(null);
    public Task<Guid?> ShowCreateWizardAsync(WizardMode mode) => Task.FromResult<Guid?>(null);
    public Task ShowChangeVersionAsync(ServerRecord server) => Task.CompletedTask;
    public List<int> PortsAsked { get; } = [];
    public Queue<bool> PortReplies { get; } = new();
    public Task<bool> AskPortAsync(int port) { PortsAsked.Add(port); return Task.FromResult(PortReplies.Count > 0 && PortReplies.Dequeue()); }
    /// <summary>Folders the "Add a server" window was asked for, and what it then says it added (null: closed).</summary>
    public List<string> AddAsked { get; } = [];
    public AddedServer? AddResult { get; set; }
    public Task<AddedServer?> ShowAddServerAsync(string folder) { AddAsked.Add(folder); return Task.FromResult(AddResult); }
    public List<Guid> MoveAsked { get; } = [];
    public Guid? MoveResult { get; set; }
    public Task<Guid?> ShowMoveToOmniHostAsync(ServerRecord server) { MoveAsked.Add(server.Id); return Task.FromResult(MoveResult); }
    public Task ShowNbtEditorAsync(string path, string title, bool serverRunning) => Task.CompletedTask;
    public Task ShowReportAsync(string? error = null) => Task.CompletedTask;
    public void ShowHelp(string pageId, bool tour, Action<CraftPanel.Core.Help.HelpAction> act) => HelpShown.Add((pageId, tour));
    public Task<int?> PickFromListAsync(string title, string message, IReadOnlyList<string> items, string confirmText = "Choose") => Task.FromResult(ListChoice);
}
