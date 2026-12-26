using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Documents;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Media;
using Avalonia.Threading;
using CraftPanel.App.Services;
using CraftPanel.App.ViewModels;
using CraftPanel.Core.Runtime;

namespace CraftPanel.App.Views;

public partial class ConsoleView : UserControl
{
    bool _follow = true;
    ConsoleViewModel? _vm;
    DispatcherTimer? _logTimer;
    const int MaxRuns = 700;

    public ConsoleView()
    {
        InitializeComponent();
        Scroller.ScrollChanged += OnScroll;
        CommandBox.KeyDown += OnCommandKey;
        DataContextChanged += (_, _) => Attach();
        Palette.Changed += OnPaletteChanged;
        DetachedFromVisualTree += (_, _) => { _logTimer?.Stop(); Palette.Changed -= OnPaletteChanged; if (_vm is not null) { _vm.LineAdded -= Append; _vm.Reset -= Rebuild; } };
    }

    void OnPaletteChanged() => Dispatcher.UIThread.Post(Rebuild);

    void Attach()
    {
        if (_vm is not null) { _vm.LineAdded -= Append; _vm.Reset -= Rebuild; }
        _vm = DataContext as ConsoleViewModel;
        if (_vm is null) return;
        _vm.LineAdded += Append;
        _vm.Reset += Rebuild;
        _logTimer ??= new DispatcherTimer { Interval = CraftPanel.Core.Performance.LightMode.LogRefresh };
        _logTimer.Tick -= OnLogTick; _logTimer.Tick += OnLogTick; _logTimer.Start();
        Rebuild();
    }

    void OnLogTick(object? s, EventArgs e) { if (_vm is { LogMode: true } && _follow) { _vm.LoadLog(); Rebuild(); } }

    IBrush Brush(string key) => this.TryFindResource(key, ActualThemeVariant, out var r) && r is IBrush b ? b : Brushes.Gray;

    /// <summary>The time and thread faint, the message plain; warnings and errors in their colour from end to end.</summary>
    Inline Line(LogLine l)
    {
        var severity = ConsoleLines.Severity(l.Text, l.Stream);
        if (severity == ConsoleSeverity.System) return new Run(l.Text + "\n") { Foreground = Brush("Cp.ConsoleAccent"), FontStyle = FontStyle.Italic };
        var colour = Brush(severity switch { ConsoleSeverity.Error => "Cp.ConsoleBad", ConsoleSeverity.Warn => "Cp.ConsoleWarn", _ => "Cp.ConsoleInk" });
        var (prefix, message) = ConsoleLines.Split(l.Text);
        var span = new Span();
        if (prefix.Length > 0) span.Inlines.Add(new Run(prefix) { Foreground = severity == ConsoleSeverity.Info ? Brush("Cp.ConsoleFaint") : colour });
        span.Inlines.Add(new Run(message + "\n") { Foreground = colour });
        return span;
    }

    void ShowEmpty(string? why) { Empty.IsVisible = why is not null; EmptyText.Text = why; }

    void Rebuild()
    {
        if (_vm is null) return;
        Output.Inlines?.Clear();
        if (_vm.LogMode)
        {
            ShowEmpty(null);
            var lines = _vm.LogText.Split('\n');
            var color = Brush("Cp.ConsoleDim");
            foreach (var line in lines.TakeLast(2500).Where(l => _vm.Filter.Length == 0 || l.Contains(_vm.Filter, StringComparison.OrdinalIgnoreCase)))
                Output.Inlines!.Add(new Run(line.TrimEnd('\r') + "\n") { Foreground = color });
            if (_vm.LogText.Length == 0) Output.Inlines!.Add(new Run("(the log file is empty or doesn't exist yet)") { Foreground = Brush("Cp.ConsoleFaint") });
        }
        else
        {
            var lines = _vm.Visible().ToList();
            foreach (var l in lines) Output.Inlines!.Add(Line(l));
            // The same words as the Mac app.
            ShowEmpty(lines.Count > 0 ? null : _vm.Filter.Length > 0 ? "No lines match that filter." : _vm.IsRunning ? "Waiting for the server to say something…" : "Start the server and its output shows up here.");
        }
        if (_follow) ScrollToEnd();
    }

    void Append(LogLine l)
    {
        var inlines = Output.Inlines!;
        ShowEmpty(null);
        inlines.Add(Line(l));
        if (inlines.Count > MaxRuns) inlines.RemoveRange(0, inlines.Count - MaxRuns);
        if (_follow) ScrollToEnd();
    }

    void ScrollToEnd() => Dispatcher.UIThread.Post(() => Scroller.ScrollToEnd(), DispatcherPriority.Background);

    // Following stops only when *you* scroll up (the offset moves up), never because new lines grew the content
    // before the follow-scroll landed; reaching the bottom again resumes it.
    void OnScroll(object? s, ScrollChangedEventArgs e)
    {
        var nearBottom = Scroller.Offset.Y + Scroller.Viewport.Height >= Scroller.Extent.Height - 40;
        if (nearBottom) _follow = true;
        else if (e.OffsetDelta.Y < -1) _follow = false;
        JumpButton.IsVisible = !_follow;
    }

    void OnJumpClick(object? s, RoutedEventArgs e) { _follow = true; JumpButton.IsVisible = false; Scroller.ScrollToEnd(); }

    void OnCommandKey(object? s, KeyEventArgs e)
    {
        if (_vm is null) return;
        if (e.Key == Key.Enter) { _vm.SendCommand.Execute(null); e.Handled = true; }
        else if (e.Key == Key.Up) { _vm.RecallHistory(-1); e.Handled = true; }
        else if (e.Key == Key.Down) { _vm.RecallHistory(1); e.Handled = true; }
    }
}
