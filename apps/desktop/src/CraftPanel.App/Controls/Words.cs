using Avalonia.Controls;
using Avalonia.Controls.Templates;

namespace CraftPanel.App.Controls;

/// <summary>How a value from a settings file is shown: "survival" as "Survival". The value itself stays as it is.</summary>
public static class Words
{
    public static readonly IDataTemplate Capital = new FuncDataTemplate<string>((s, _) => new TextBlock { Text = Capitalized(s) });
    public static string Capitalized(string? s) => string.IsNullOrEmpty(s) ? "" : char.ToUpper(s[0]) + s[1..];
}
