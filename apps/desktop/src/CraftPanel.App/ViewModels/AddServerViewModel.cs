using CraftPanel.App.Services;
using CraftPanel.Core;
using CraftPanel.Core.Adapters;

namespace CraftPanel.App.ViewModels;

/// <summary>What the window added: the server, and for the other games what was set up and what is left to do.</summary>
public sealed record AddedServer(Guid Id, string Label, IReadOnlyList<string> Notes);

/// <summary>"Add a server": look at a folder, show what was found, let the person name it and add it.
/// The same window as <c>AddServerSheet</c> in the Mac app.</summary>
public sealed class AddServerViewModel : ViewModelBase
{
    public const string Title = "Add a server";
    public const string Line = "From a folder you already have.";
    public const string Verb = "Add server";
    public const string NothingTitle = "Nothing detected";
    public const string NothingMessage = "This doesn't look like a Minecraft server folder.";

    /// <summary>Looks at the folder. Tests give their own.</summary>
    public static Func<string, Task<DetectionResult>> Detect { get; set; } = dir => ServerDetector.DetectAsync(dir);

    readonly string _folder;
    DetectionResult? _result;
    string _name, _javaPath, _error = "", _nothing = NothingMessage;
    double _ram;
    bool _scanning = true;

    public event Action? RequestClose;

    public AddServerViewModel(string folder)
    {
        _folder = folder;
        _name = FolderName;
        _javaPath = AppServices.Settings.DefaultJava;
        _ram = AppServices.Settings.DefaultRamMB;
        AddCommand = new RelayCommand(Add, () => Found && Added is null);
        Loaded = LookAsync();
    }

    /// <summary>Done when the folder has been looked at.</summary>
    public Task Loaded { get; }
    public AddedServer? Added { get; private set; }

    public string FolderName => Path.GetFileName(_folder.TrimEnd('/', '\\'));
    public string ScanningText => $"Looking in {FolderName}…";
    public bool Scanning { get => _scanning; private set => Set(ref _scanning, value); }
    public bool Found => _result is { Detected: true, ServerType: not null, LaunchTarget: not null };
    public bool Nothing => !Scanning && !Found;
    public string NothingText => _nothing;
    /// <summary>Null when there is nothing to add: the window then only offers Close.</summary>
    public string? VerbNow => Nothing ? null : Verb;

    public string TypeLabel => _result?.ServerType?.Label() ?? "";
    public string McVersion => _result?.McVersion ?? "";
    public bool HasMcVersion => McVersion.Length > 0;
    public string LaunchTarget => _result?.LaunchTarget ?? "";
    public IReadOnlyList<string> Evidence => _result?.Evidence ?? [];
    public bool HasEvidence => Evidence.Count > 0;
    public IReadOnlyList<string> Warnings => _result?.Warnings ?? [];
    public bool UsesJava => _result?.ServerType?.UsesJava() == true;

    public string Name { get => _name; set => Set(ref _name, value); }
    public string JavaPath { get => _javaPath; set => Set(ref _javaPath, value); }
    public double Ram { get => _ram; set { if (Set(ref _ram, value)) Raise(nameof(RamText)); } }
    public string RamText => RamAdvisor.Gb((int)_ram);
    public string Error { get => _error; private set => Set(ref _error, value); }
    public RelayCommand AddCommand { get; }

    async Task LookAsync()
    {
        try
        {
            _result = await Detect(_folder);
            if (_result.Warnings.Count > 0) _nothing = _result.Warnings[0];
            if (_result.Java?.Path is { Length: > 0 } java) _javaPath = java;
        }
        catch (Exception e) { _result = null; _nothing = e.Message; }
        _scanning = false;
        foreach (var n in new[] { nameof(Scanning), nameof(Found), nameof(Nothing), nameof(NothingText), nameof(VerbNow), nameof(TypeLabel), nameof(McVersion), nameof(HasMcVersion),
            nameof(LaunchTarget), nameof(Evidence), nameof(HasEvidence), nameof(Warnings), nameof(UsesJava), nameof(JavaPath) }) Raise(n);
        AddCommand.RaiseCanExecuteChanged();
    }

    void Add()
    {
        if (!Found || Added is not null) return;
        var type = _result!.ServerType!.Value;
        var rec = new ServerRecord
        {
            Name = Name.Trim().Length > 0 ? Name.Trim() : FolderName, Path = _folder, ServerType = type,
            LaunchTarget = _result.LaunchTarget!, McVersion = _result.McVersion, JavaPath = type.UsesJava() ? JavaPath.Trim() : "",
            RamMB = (uint)Ram, Schedule = ScheduleConfig.For(type),
        };
        Error = "";
        try
        {
            IReadOnlyList<string> notes = [];
            if (type.IsGame())
            {
                var fix = GameServers.Fix(type, _folder, rec.Name);
                notes = fix.Done.Concat(fix.ToDo.Select(t => "To do: " + t)).ToList();
            }
            AppServices.Store.Add(rec);
            Added = new AddedServer(rec.Id, type.Label(), notes);
            AddCommand.RaiseCanExecuteChanged();
            RequestClose?.Invoke();
        }
        catch (Exception e) { Error = e.Message; }
    }
}
