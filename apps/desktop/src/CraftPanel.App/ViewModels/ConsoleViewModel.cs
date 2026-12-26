using CraftPanel.Core.Adapters;
using CraftPanel.App.Services;
using CraftPanel.Core;
using CraftPanel.Core.Runtime;

namespace CraftPanel.App.ViewModels;

public sealed class ConsoleViewModel : ViewModelBase, IDisposable
{
    readonly ServerItemViewModel _server;
    readonly List<string> _history = [];
    int _historyIndex = -1;
    string _command = "", _filter = "";
    bool _logMode;
    string _logText = "";

    public ServerRuntime Runtime => _server.Runtime;
    public ServerItemViewModel Server => _server;

    /// <summary>Raised on the UI thread for every new console line.</summary>
    public event Action<LogLine>? LineAdded;
    /// <summary>Raised when the whole view should be rebuilt (filter changed, cleared, mode switched).</summary>
    public event Action? Reset;

    public ConsoleViewModel(ServerItemViewModel server)
    {
        _server = server;
        Runtime.LineAdded += OnLine;
        Runtime.StateChanged += OnState;
        SendCommand = new RelayCommand(Send, () => Runtime.IsRunning);
        ClearCommand = new RelayCommand(() => { Cleared = Runtime.Lines().LastOrDefault()?.Id ?? 0; Reset?.Invoke(); RaiseCounts(); });
        AcceptEulaCommand = new AsyncCommand(() => { AcceptEula(); return Task.CompletedTask; });
        RefreshCommand = new RelayCommand(() => { LoadLog(); Reset?.Invoke(); });
        ReadEulaCommand = new RelayCommand(() => Dialogs.Current.OpenUrl(Eula.Url));
        AppServices.Metrics.Sampled += OnSample;
        CopyCommand = new RelayCommand(() => { Dialogs.Current.CopyText(_logMode ? _logText : string.Join("\n", Visible().Select(l => l.Text))); ToastService.Shared.Show("Console copied", "Paste it where you need help.", "copy", "ok"); });
        OpenLogsCommand = new RelayCommand(() => Dialogs.Current.OpenFolder(Path.Combine(_server.Record.Path, "logs")));
        RaiseCounts();
    }

    public long Cleared { get; private set; }

    public RelayCommand RefreshCommand { get; }
    public RelayCommand ReadEulaCommand { get; }
    public bool Reattached => Runtime.IsRunning && Runtime.Reattached;
    public bool Snapshot => _logMode && !Runtime.IsRunning;

    int _errors, _shown;
    bool _countPending;
    public int ErrorCount => _errors;
    public bool HasErrors => LiveMode && _errors > 0;
    public string ErrorText => _errors == 1 ? "1 error" : $"{_errors} errors";
    public string LineText => $"{_shown} line{(_shown == 1 ? "" : "s")}" + (_filter.Length == 0 ? "" : $" of {Runtime.Lines().Count}");

    /// <summary>One pass over the lines for both numbers.</summary>
    void RaiseCounts()
    {
        _errors = _shown = 0;
        foreach (var l in Visible()) { _shown++; if (ConsoleLines.Severity(l.Text, l.Stream) == ConsoleSeverity.Error) _errors++; }
        Raise(nameof(ErrorCount)); Raise(nameof(HasErrors)); Raise(nameof(ErrorText)); Raise(nameof(LineText));
    }

    /// <summary>A chatty server writes many lines a second; the numbers are worked out four times a second at most.</summary>
    void CountSoon()
    {
        if (_countPending) return;
        _countPending = true;
        Task.Delay(250).ContinueWith(_ => Ui.Post(() => { _countPending = false; RaiseCounts(); }));
    }

    // ---- the low strip of memory and CPU
    IReadOnlyList<MetricSample> Samples => AppServices.Metrics.For(_server.Id).TakeLast(48).ToList();
    public IReadOnlyList<double> RamSeries { get { var s = Samples; var top = Math.Max(1024, s.Count == 0 ? 0 : s.Max(x => x.RamMB)) * 1.15; return s.Select(x => x.RamMB / top * 100).ToList(); } }
    public IReadOnlyList<double> CpuSeries => Samples.Select(x => x.CpuPct).ToList();
    void OnSample() => Ui.Post(() => { Raise(nameof(RamSeries)); Raise(nameof(CpuSeries)); });

    public bool LogMode
    {
        get => _logMode;
        set { if (Set(ref _logMode, value)) { Raise(nameof(LiveMode)); Raise(nameof(Snapshot)); if (value) LoadLog(); Reset?.Invoke(); RaiseCounts(); } }
    }
    public bool LiveMode { get => !_logMode; set { if (value) LogMode = false; } }
    public string LogText => _logText;
    public IReadOnlyList<LogFinding> Findings
    {
        get
        {
            var text = _logMode ? _logText : string.Join("\n", Runtime.Lines().TakeLast(500).Select(l => l.Text));
            // Room is short: one finding beside another notice, two on their own.
            return LogAnalyzer.Analyze(text).Where(f => f.Id != "eula").Take(NeedsEula || Reattached || Runtime.Status == ServerStatus.Crashed ? 1 : 2).ToList();
        }
    }
    public bool HasFindings => Findings.Count > 0;

    public string Command { get => _command; set => Set(ref _command, value); }
    public string Filter { get => _filter; set { if (Set(ref _filter, value)) { Reset?.Invoke(); RaiseCounts(); } } }
    public bool IsRunning => Runtime.IsRunning;
    public bool NeedsEula => Runtime.NeedsEula && !Runtime.IsRunning;
    public string Placeholder => Runtime.IsRunning ? "Type a command — say hi, op Steve, whitelist add…" : "Start the server to send commands";

    public RelayCommand SendCommand { get; }
    public RelayCommand ClearCommand { get; }
    public RelayCommand CopyCommand { get; }
    public RelayCommand OpenLogsCommand { get; }
    public AsyncCommand AcceptEulaCommand { get; }

    public IEnumerable<LogLine> Visible()
    {
        var f = _filter.Trim();
        return Runtime.Lines().Where(l => l.Id > Cleared && (f.Length == 0 || l.Text.Contains(f, StringComparison.OrdinalIgnoreCase)));
    }

    public bool Matches(LogLine l) => l.Id > Cleared && (_filter.Trim().Length == 0 || l.Text.Contains(_filter.Trim(), StringComparison.OrdinalIgnoreCase));

    void OnLine(LogLine l) => Ui.Post(() => { if (!_logMode && Matches(l)) { LineAdded?.Invoke(l); CountSoon(); } });

    void OnState() => Ui.Post(() =>
    {
        Raise(nameof(IsRunning)); Raise(nameof(Reattached)); Raise(nameof(Snapshot)); Raise(nameof(Findings)); Raise(nameof(HasFindings)); Raise(nameof(NeedsEula)); Raise(nameof(Placeholder)); SendCommand.RaiseCanExecuteChanged();
        if (_logMode) LoadLog();
    });

    void Send()
    {
        var text = Command.Trim();
        if (text.Length == 0 || !Runtime.IsRunning) return;
        try
        {
            Runtime.SendCommand(text);
            Runtime.Push(LogStream.System, "> " + text);
            if (_history.Count == 0 || _history[^1] != text) _history.Add(text);
            if (_history.Count > 200) _history.RemoveAt(0);
            _historyIndex = -1;
            Command = "";
        }
        catch (Exception e) { Runtime.Push(LogStream.System, e.Message); }
    }

    /// <summary>Up (-1) / Down (+1) through previously sent commands.</summary>
    public void RecallHistory(int direction)
    {
        if (_history.Count == 0) return;
        var next = _historyIndex switch { -1 => direction < 0 ? _history.Count - 1 : -1, var i => i + direction };
        if (next < 0 && _historyIndex >= 0) { _historyIndex = -1; Command = ""; return; }
        if (next < 0 || next >= _history.Count) { if (next >= _history.Count) { _historyIndex = -1; Command = ""; } return; }
        _historyIndex = next;
        Command = _history[next];
    }

    public void LoadLog()
    {
        var file = Path.Combine(_server.Record.Path, "logs", "latest.log");
        try
        {
            if (!File.Exists(file)) { _logText = ""; Raise(nameof(LogText)); return; }
            using var fs = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            const int max = 400 * 1024;
            if (fs.Length > max) fs.Seek(-max, SeekOrigin.End);
            _logText = new StreamReader(fs).ReadToEnd();
        }
        catch (IOException e) { _logText = "Couldn't read the log: " + e.Message; }
        Raise(nameof(LogText)); Raise(nameof(Findings)); Raise(nameof(HasFindings));
    }

    void AcceptEula()
    {
        Eula.Write(_server.Record.Path);
        Runtime.Push(LogStream.System, "EULA accepted. Starting…");
        try { Runtime.Start(_server.Record); } catch (Exception e) { Runtime.Push(LogStream.System, e.Message); }
    }

    public void Dispose()
    {
        Runtime.LineAdded -= OnLine;
        Runtime.StateChanged -= OnState;
        AppServices.Metrics.Sampled -= OnSample;
    }
}
