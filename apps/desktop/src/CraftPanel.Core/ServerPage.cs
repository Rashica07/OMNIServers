using CraftPanel.Core.Runtime;
using CraftPanel.Core.Adapters;

namespace CraftPanel.Core;

/// <summary>The rules of the server page, kept apart from the drawing so both apps can be tested with the same table
/// (<c>ServerPage.swift</c> in the Mac app). See docs/design.md, section 7.</summary>
public static class ServerPage
{
    public const double RailWide = 176, RailNarrow = 60, Players = 200, Section = 520;

    public readonly record struct Layout(bool RailNames, bool ShowPlayers);

    /// <summary><paramref name="width"/> is the whole content pane. The players list closes first, then the list of pages shows only icons.</summary>
    public static Layout LayoutFor(double width, bool running) =>
        running && width - RailWide - Players >= Section ? new(true, true) : new(width - RailWide >= Section, false);

    /// <summary>The header's one big button.</summary>
    public readonly record struct Power(string Word, string? Icon, bool Primary, bool Busy);

    public static Power PowerFor(ServerStatus status) => status switch
    {
        ServerStatus.Starting or ServerStatus.Running => new("Stop", "stop", false, false),
        ServerStatus.Stopping => new("Stopping…", null, false, true),
        _ => new("Start", "play", true, false),
    };
}
