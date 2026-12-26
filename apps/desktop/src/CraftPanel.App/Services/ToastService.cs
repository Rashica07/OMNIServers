using Avalonia.Threading;
using CraftPanel.App.ViewModels;

namespace CraftPanel.App.Services;

public sealed class ToastItem(string title, string subtitle, string icon, string tone, Guid? serverId, int? seconds = null)
{
    public string Title { get; } = title;
    public string Subtitle { get; } = subtitle;
    public string Icon { get; } = icon;
    public string Tone { get; } = tone;
    /// <summary>A player notice: its button opens this server's Chat.</summary>
    public Guid? ServerId { get; } = serverId;
    public bool HasServer => ServerId is not null;
    public bool HasSubtitle => Subtitle.Length > 0;
    public int Seconds { get; } = seconds ?? (tone is "bad" ? 8 : 5);
    /// <summary>The icon's colour is a style in Styles/Controls.axaml, so it follows a new theme by itself.</summary>
    public bool IsOk => Tone == "ok";
    public bool IsWarn => Tone == "warn";
    public bool IsBad => Tone == "bad";
}

/// <summary>
/// Short notices at the bottom of the window: copied, saved, a player joined. One at a time, like just UI's Toaster: a new
/// one takes the place of the old one. Only an error is protected: it stays its full time, and what comes after it waits,
/// so "Copied" can't hide a problem nobody has read yet. The same rules as <c>Toasts.swift</c> in the Mac app.
/// </summary>
public sealed class ToastService : ViewModelBase
{
    public static ToastService Shared { get; } = new();

    ToastItem? _current;
    DispatcherTimer? _timer;

    public ToastItem? Current { get => _current; private set => Set(ref _current, value); }
    /// <summary>The newest notice that came while an error was on screen.</summary>
    public ToastItem? Next { get; private set; }

    /// <param name="seconds">Only for something that takes longer than a notice, like a download.</param>
    public void Show(string title, string subtitle = "", string icon = "info", string tone = "info", Guid? serverId = null, int? seconds = null) => Ui.Post(() =>
    {
        var t = new ToastItem(title, subtitle, icon, tone, serverId, seconds);
        if (Current is { IsBad: true } && !t.IsBad) Next = t; else Put(t);
    });

    public void Error(string message) => Show(message, "", "alert-octagon", "bad");

    /// <summary>Takes a notice away, by hand or because its time is up.</summary>
    public void Dismiss(ToastItem t)
    {
        if (Current != t) return;
        _timer?.Stop();
        var waiting = Next; Next = null;
        if (waiting is null) Current = null; else Put(waiting);
    }

    void Put(ToastItem t)
    {
        if (t.IsBad) Next = null;
        Current = t;
        _timer?.Stop();
        _timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(t.Seconds) };
        _timer.Tick += (_, _) => Dismiss(t);
        _timer.Start();
    }

    /// <summary>For tests, which share one app: nothing on screen and nothing waiting.</summary>
    public void Clear() { _timer?.Stop(); Next = null; Current = null; }
}
