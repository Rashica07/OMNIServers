import SwiftUI

/// The rules of the server page, kept apart from the drawing so both apps can be tested with the same table
/// (`ServerPage.cs` in the Windows/Linux app). See docs/design.md, section 7.
nonisolated enum ServerPage {
    static let railWide: CGFloat = 176, railNarrow: CGFloat = 60, players: CGFloat = 200, section: CGFloat = 520

    struct Layout: Equatable { var railNames: Bool; var players: Bool }

    /// `width` is the whole content pane. The players list closes first, then the list of pages shows only icons.
    static func layout(width: CGFloat, running: Bool) -> Layout {
        if running, width - railWide - players >= section { return Layout(railNames: true, players: true) }
        return Layout(railNames: width - railWide >= section, players: false)
    }

    /// The header's one big button.
    struct Power: Equatable { var word: String; var icon: String?; var primary: Bool; var busy: Bool }

    static func power(_ status: ServerStatus) -> Power {
        switch status {
        case .stopped, .crashed, .unknown: Power(word: "Start", icon: "play", primary: true, busy: false)
        case .starting, .running: Power(word: "Stop", icon: "stop", primary: false, busy: false)
        case .stopping: Power(word: "Stopping…", icon: nil, primary: false, busy: true)
        }
    }
}
