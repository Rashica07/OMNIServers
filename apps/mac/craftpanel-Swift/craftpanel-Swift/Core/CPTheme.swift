import SwiftUI
import CoreText

/// One colour value: `0xRRGGBB` plus how see-through it is (1 = solid).
struct CPToken: Sendable, Equatable {
    let rgb: UInt32
    let alpha: Double
    init(_ rgb: UInt32, _ alpha: Double = 1) { self.rgb = rgb; self.alpha = alpha }
    var color: Color { alpha == 1 ? Color(hex: rgb) : Color(hex: rgb).opacity(alpha) }

    /// The solid colour you see when this one lies on `below`.
    func on(_ below: CPToken) -> CPToken {
        var mixed: UInt32 = 0
        for shift in [16, 8, 0] as [UInt32] {
            let top = Double(rgb >> shift & 0xFF), under = Double(below.rgb >> shift & 0xFF)
            mixed |= UInt32((top * alpha + under * (1 - alpha)).rounded()) << shift
        }
        return CPToken(mixed)
    }
}

extension CPPalette {
    /// Example text in an empty field: just UI's 60% of the text colour. Mixed beforehand, because SwiftUI draws a
    /// prompt twice and see-through grey on see-through grey comes out nearly as dark as typed text.
    var placeholder: CPToken { CPToken(ink.rgb, 0.6).on(field.on(solid)) }
}

/// The two themes. The accent colour is chosen separately (`CPAccentID`).
enum CPThemeID: String, CaseIterable, Identifiable, Sendable {
    case dark, light
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    func palette(_ accent: CPAccentID = .crimson) -> CPPalette {
        var p: CPPalette = self == .light ? .light : .dark
        p.accents = self == .light ? accent.light : accent.dark
        return p
    }
}

/// Holds the active palette. It is observable, so every view that reads a `CPColor` redraws by itself when the theme,
/// the accent or the glass setting changes, and nobody loses their place in the app.
@Observable
final class CPPaletteBox: @unchecked Sendable {
    static let shared = CPPaletteBox()
    var palette: CPPalette = .dark
    /// Glass panes over the picture. Off = solid panes and no picture (Light mode, Reduce transparency, Increase contrast).
    var glass = true
}

/// The token values are in `DesignTokens.swift`, generated from `docs/design-tokens.json`.
/// `bg` (content pane) and `surface` (sidebar pane) are missing here on purpose: each is painted exactly once, by
/// `cpPane` in `GlassPane.swift`. Two see-through panes on top of each other would hide the picture.
extension CPColor {
    static var palette: CPPalette {
        get { CPPaletteBox.shared.palette }
        set { CPPaletteBox.shared.palette = newValue }
    }
    static var accentLine: Color { palette.accents.accent.color.opacity(0.25) }
    static var accentRing: Color { palette.accents.accent.color.opacity(0.4) }
}

/// Motion tokens (`--cp-ease`, `--cp-t-*`): ease-out, nothing bouncy.
enum CPMotion {
    static let fast = Animation.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.12)
    static let base = Animation.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.16)
    static let slow = Animation.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.22)
}

/// Spacing: Tailwind's 4 px scale, which the web UI uses unmodified.
enum CPSpace {
    static let s1: CGFloat = 4, s2: CGFloat = 8, s3: CGFloat = 12, s4: CGFloat = 16
    static let s5: CGFloat = 20, s6: CGFloat = 24, s8: CGFloat = 32, s10: CGFloat = 40
    /// `--cp-control-h`
    static let controlH: CGFloat = 32
    static let sidebarWidth: CGFloat = 268
}

/// Type roles. All text is Allo, shipped as four fixed cuts so the Mac and the Windows/Linux app use the same files.
/// If a cut can't be loaded the system font takes over. Code and console text stay in the system's monospaced font.
enum CPFont {
    private static let cuts: Set<String> = {
        var loaded = Set<String>()
        for cut in ["Regular", "Medium", "SemiBold", "Bold"] {
            guard let url = Bundle.main.url(forResource: "Allo-\(cut)", withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if NSFont(name: "Allo-\(cut)", size: 12) != nil { loaded.insert(cut) }
        }
        return loaded
    }()

    /// The cut that stands in for a weight. The cut itself is chosen (instead of `.weight()`), so the system never fakes a bold.
    static func cut(for weight: Font.Weight) -> String {
        switch weight {
        case .medium: "Medium"
        case .semibold: "SemiBold"
        case .bold, .heavy, .black: "Bold"
        default: "Regular"
        }
    }

    static func text(_ size: CGFloat = 13, weight: Font.Weight = .regular) -> Font {
        let cut = cut(for: weight)
        guard cuts.contains(cut) else { return .system(size: size, weight: weight) }
        return .custom("Allo-\(cut)", fixedSize: size)
    }
    static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font { text(size, weight: weight) }
    static func mono(_ size: CGFloat = 12) -> Font { .system(size: size, design: .monospaced) }

    // The sizes of design.md section 4. Screens ask for a role, not a number.
    static func tiny(_ weight: Font.Weight = .regular) -> Font { text(11, weight: weight) }
    static func caption(_ weight: Font.Weight = .regular) -> Font { text(12, weight: weight) }
    static func body(_ weight: Font.Weight = .regular) -> Font { text(14, weight: weight) }
    static func cardTitle(_ weight: Font.Weight = .bold) -> Font { text(16, weight: weight) }
    static func section(_ weight: Font.Weight = .semibold) -> Font { text(24, weight: weight) }
    static func number(_ weight: Font.Weight = .semibold) -> Font { text(26, weight: weight).monospacedDigit() }
    static func title(_ weight: Font.Weight = .semibold) -> Font { text(32, weight: weight) }
}

/// Icon sizes: beside small print, in buttons and fields (16, 18), in rows (20), and alone in an empty or waiting box.
enum CPIcon {
    static func micro(_ weight: Font.Weight = .regular) -> Font { .system(size: 12, weight: weight) }
    static func small(_ weight: Font.Weight = .regular) -> Font { .system(size: 14, weight: weight) }
    static func field(_ weight: Font.Weight = .regular) -> Font { .system(size: 16, weight: weight) }
    static func button(_ weight: Font.Weight = .regular) -> Font { .system(size: 18, weight: weight) }
    static func row(_ weight: Font.Weight = .regular) -> Font { .system(size: 20, weight: weight) }
    static func hero(_ weight: Font.Weight = .regular) -> Font { .system(size: 28, weight: weight) }
}

extension Color {
    /// `Color(hex: 0xC83246)`: for the token values and Minecraft's own chat colours.
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

/// Corner radius scale, ported 1:1 from `index.css`'s `--cp-r-*` (macOS
/// values -- Windows' tighter `:root[data-os="win"]` overrides have no
/// counterpart here since this build only ever targets macOS).
enum CPRadius {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 9
    static let md: CGFloat = 13
    static let lg: CGFloat = 17
    static let xl: CGFloat = 22
    static let xl2: CGFloat = 28
}

/// Depth, ported from `--cp-sh-1/2/3` -- each CSS token stacks two
/// box-shadows (a colored drop + a hairline inset highlight); SwiftUI's
/// `.shadow()` only draws the drop half per call, so these apply as two
/// stacked `.shadow()` modifiers to get the same layered softness. The
/// inset top highlight CSS adds has no cheap SwiftUI equivalent and is
/// skipped -- the drop shadows alone carry the "soft depth, never a hard
/// edge" feel these tokens are actually for.
extension View {
    /// Cards, dropdowns sitting on a surface -- `--cp-sh-1`.
    func cpShadowE1() -> some View {
        self.shadow(color: .black.opacity(0.22), radius: 2, x: 0, y: 1)
    }
    /// Popovers, menus -- `--cp-sh-2`.
    func cpShadowE2() -> some View {
        self
            .shadow(color: .black.opacity(0.28), radius: 6, x: 0, y: 4)
            .shadow(color: .black.opacity(0.18), radius: 1, x: 0, y: 1)
    }
    /// Modals, the command palette -- `--cp-sh-3`.
    func cpShadowE3() -> some View {
        self
            .shadow(color: .black.opacity(0.4), radius: 22, x: 0, y: 18)
            .shadow(color: .black.opacity(0.22), radius: 6, x: 0, y: 4)
    }
}
