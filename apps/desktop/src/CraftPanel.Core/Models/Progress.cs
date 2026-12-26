namespace CraftPanel.Core;

public sealed record ProvisionProgress(string Stage, string Message, int? Pct = null)
{
    /// <summary>"Downloading Minecraft 26.2… 40%"</summary>
    public string Line => Pct is { } pct and < 100 ? $"{Message} {pct}%" : Message;
}

public class ProvisionException(string message, Exception? inner = null) : Exception(message, inner);
