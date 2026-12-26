namespace CraftPanel.Core;

/// <summary>A time of day as it is typed into a field. The same reading as <c>CPTimeField.read</c> in the Mac app.</summary>
public static class ScheduleTime
{
    /// <summary>"9", "9:5", "09:05" and "0905" as "HH:MM"; null when it is no time of day.</summary>
    public static string? Read(string? text)
    {
        var s = (text ?? "").Trim();
        var parts = s.Split(':');
        if (parts.Length == 1) parts = s.Length <= 2 ? [s, "0"] : [s[..^2], s[^2..]];
        if (parts.Length != 2 || parts.Any(p => p.Length is 0 or > 2 || !p.All(char.IsAsciiDigit))) return null;
        int h = int.Parse(parts[0]), m = int.Parse(parts[1]);
        return h < 24 && m < 60 ? $"{h:00}:{m:00}" : null;
    }
}
