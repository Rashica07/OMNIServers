import AppKit
import Observation

/// The active theme, accent and glass setting. Theme and accent are saved.
@MainActor @Observable
final class ThemeStore {
    /// Tests put their own store here, so they never touch the saved theme of the installed app.
    static var shared = ThemeStore()
    private(set) var theme: CPThemeID
    private(set) var accent: CPAccentID
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        (theme, accent) = Self.resolve(theme: defaults.string(forKey: "cp.theme"), accent: defaults.string(forKey: "cp.accent"))
        apply()
        refreshGlass()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshGlass() }
        }
    }

    /// What a saved choice means today. The old Midnight and Sunset themes were Dark with another accent, so they become exactly that.
    nonisolated static func resolve(theme: String?, accent: String?) -> (CPThemeID, CPAccentID) {
        let chosen = CPAccentID(rawValue: accent ?? "")
        return switch theme {
        case "midnight": (.dark, chosen ?? .blue)
        case "sunset": (.dark, chosen ?? .yellow)
        default: (CPThemeID(rawValue: theme ?? "") ?? .dark, chosen ?? .crimson)
        }
    }

    func set(_ t: CPThemeID) { theme = t; save() }
    func set(_ a: CPAccentID) { accent = a; save() }

    /// Glass costs a little graphics power and some people can't read on it, so these settings turn it off.
    func refreshGlass() {
        let ws = NSWorkspace.shared
        CPPaletteBox.shared.glass = !(AppDefaults.lightMode || ws.accessibilityDisplayShouldReduceTransparency || ws.accessibilityDisplayShouldIncreaseContrast)
    }

    private func save() {
        apply()
        defaults.set(theme.rawValue, forKey: "cp.theme")
        defaults.set(accent.rawValue, forKey: "cp.accent")
    }
    private func apply() { CPColor.palette = theme.palette(accent) }
}
