namespace CraftPanel.Core.Runtime;

public enum ConsoleSeverity { Info, Warn, Error, System }

/// <summary>How a console line is coloured. The same rule as <c>ConsoleLineStyle</c> in the Mac app.</summary>
public static class ConsoleLines
{
    public static ConsoleSeverity Severity(string text, LogStream stream)
    {
        if (stream == LogStream.System) return ConsoleSeverity.System;
        var up = text.ToUpperInvariant();
        if (up.Contains("/ERROR") || up.Contains(" ERROR]") || up.Contains("/FATAL") || up.Contains("SEVERE")) return ConsoleSeverity.Error;
        if (up.Contains("/WARN") || up.Contains(" WARN]")) return ConsoleSeverity.Warn;
        // Java stack traces mostly arrive on the error stream with no word for it.
        return stream == LogStream.Stderr ? ConsoleSeverity.Error : ConsoleSeverity.Info;
    }

    /// <summary>The time and thread in front, with its ": ", and what is left. Empty prefix when the line doesn't start with "[".</summary>
    public static (string Prefix, string Message) Split(string text)
    {
        if (!text.StartsWith('[')) return ("", text);
        int depth = 0, close = -1;
        for (var i = 0; i < text.Length; i++)
        {
            var c = text[i];
            if (c == '[') depth++;
            else if (c == ']') { if (--depth == 0) close = i; }
            else if (depth == 0 && c != ' ' && c != ':') break;
        }
        if (close < 0) return ("", text);
        var end = close + 1;
        while (end < text.Length && (text[end] == ':' || text[end] == ' ')) end++;
        return (text[..end], text[end..]);
    }
}
