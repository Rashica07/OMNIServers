// Generated from docs/design-tokens.json by scripts/gen_tokens.py. Change the JSON, not this file.
import SwiftUI

/// Every colour of one theme. What each name is for: docs/design.md, section 3.
struct CPPalette: Sendable, Equatable {
    var backdrop: CPToken
    var bg: CPToken
    var surface: CPToken
    var surface2: CPToken
    var surface3: CPToken
    var surface4: CPToken
    var overlay: CPToken
    var solid: CPToken
    var field: CPToken
    var lineSoft: CPToken
    var line: CPToken
    var lineStrong: CPToken
    var ink: CPToken
    var inkDim: CPToken
    var inkFaint: CPToken
    var inkGhost: CPToken
    var focus: CPToken
    var ok: CPToken
    var okSoft: CPToken
    var okMuted: CPToken
    var warn: CPToken
    var warnSoft: CPToken
    var warnMuted: CPToken
    var bad: CPToken
    var badSoft: CPToken
    var badMuted: CPToken
    var info: CPToken
    var infoSoft: CPToken
    var infoMuted: CPToken
    var danger: CPToken
    var dangerHover: CPToken
    var dangerLine: CPToken
    var onDanger: CPToken
    var console: CPToken
    var consoleLine: CPToken
    var consoleInk: CPToken
    var consoleDim: CPToken
    var consoleFaint: CPToken
    var consoleOk: CPToken
    var consoleWarn: CPToken
    var consoleBad: CPToken
    var consoleAccent: CPToken
    var chart: CPToken
    var accents: CPAccentShades
    var isLight: Bool
}

/// The colours that follow the chosen accent.
struct CPAccentShades: Sendable, Equatable {
    var accent: CPToken
    var accentHover: CPToken
    var accentPress: CPToken
    var accentSoft: CPToken
    var accentMuted: CPToken
    var onAccent: CPToken
}

extension CPPalette {
    static let dark = CPPalette(
        backdrop: CPToken(0x07090E),
        bg: CPToken(0x0C0E14, 0.86),
        surface: CPToken(0x10121A, 0.84),
        surface2: CPToken(0xFFFFFF, 0.035),
        surface3: CPToken(0xFFFFFF, 0.055),
        surface4: CPToken(0xFFFFFF, 0.16),
        overlay: CPToken(0x0D0F16, 0.96),
        solid: CPToken(0x17171D),
        field: CPToken(0x000000, 0.45),
        lineSoft: CPToken(0xFFFFFF, 0.09),
        line: CPToken(0xFFFFFF, 0.12),
        lineStrong: CPToken(0xFFFFFF, 0.24),
        ink: CPToken(0xFFFFFF),
        inkDim: CPToken(0xB4B4BC),
        inkFaint: CPToken(0xA6A6AE),
        inkGhost: CPToken(0xFFFFFF, 0.4),
        focus: CPToken(0xFFFFFF),
        ok: CPToken(0x4ADE80),
        okSoft: CPToken(0x4ADE80),
        okMuted: CPToken(0x4ADE80, 0.12),
        warn: CPToken(0xFCD34D),
        warnSoft: CPToken(0xFCD34D),
        warnMuted: CPToken(0xFCD34D, 0.12),
        bad: CPToken(0xF87171),
        badSoft: CPToken(0xFCA5A5),
        badMuted: CPToken(0xF87171, 0.12),
        info: CPToken(0xB4B4BC),
        infoSoft: CPToken(0xB4B4BC),
        infoMuted: CPToken(0xFFFFFF, 0.055),
        danger: CPToken(0xEF4444, 0.14),
        dangerHover: CPToken(0xEF4444, 0.24),
        dangerLine: CPToken(0xEF4444, 0.3),
        onDanger: CPToken(0xFCA5A5),
        console: CPToken(0x08090D),
        consoleLine: CPToken(0xFFFFFF, 0.12),
        consoleInk: CPToken(0xFFFFFF),
        consoleDim: CPToken(0xB4B4BC),
        consoleFaint: CPToken(0xA6A6AE),
        consoleOk: CPToken(0x4ADE80),
        consoleWarn: CPToken(0xFCD34D),
        consoleBad: CPToken(0xF87171),
        consoleAccent: CPToken(0xF0707F),
        chart: CPToken(0x0A84FF),
        accents: CPAccentID.crimson.dark, isLight: false)
    static let light = CPPalette(
        backdrop: CPToken(0xEAEAEE),
        bg: CPToken(0xF7F7F9, 0.91),
        surface: CPToken(0xEAEAEE, 0.91),
        surface2: CPToken(0x000000, 0.03),
        surface3: CPToken(0x000000, 0.05),
        surface4: CPToken(0x000000, 0.1),
        overlay: CPToken(0xF4F4F7, 0.96),
        solid: CPToken(0xF7F7F9),
        field: CPToken(0xFFFFFF, 0.75),
        lineSoft: CPToken(0x000000, 0.06),
        line: CPToken(0x000000, 0.1),
        lineStrong: CPToken(0x000000, 0.2),
        ink: CPToken(0x1D1D1F),
        inkDim: CPToken(0x4E4E54),
        inkFaint: CPToken(0x59595F),
        inkGhost: CPToken(0x1D1D1F, 0.4),
        focus: CPToken(0x1D1D1F),
        ok: CPToken(0x176A35),
        okSoft: CPToken(0x166432),
        okMuted: CPToken(0x176A35, 0.1),
        warn: CPToken(0x6E4C00),
        warnSoft: CPToken(0x6E4C00),
        warnMuted: CPToken(0x6E4C00, 0.1),
        bad: CPToken(0xB0243A),
        badSoft: CPToken(0xA42136),
        badMuted: CPToken(0xB0243A, 0.1),
        info: CPToken(0x4E4E54),
        infoSoft: CPToken(0x4E4E54),
        infoMuted: CPToken(0x000000, 0.05),
        danger: CPToken(0xB0243A, 0.1),
        dangerHover: CPToken(0xB0243A, 0.18),
        dangerLine: CPToken(0xB0243A, 0.3),
        onDanger: CPToken(0x991F32),
        console: CPToken(0x08090D),
        consoleLine: CPToken(0xFFFFFF, 0.12),
        consoleInk: CPToken(0xFFFFFF),
        consoleDim: CPToken(0xB4B4BC),
        consoleFaint: CPToken(0xA6A6AE),
        consoleOk: CPToken(0x4ADE80),
        consoleWarn: CPToken(0xFCD34D),
        consoleBad: CPToken(0xF87171),
        consoleAccent: CPToken(0xF0707F),
        chart: CPToken(0x0A84FF),
        accents: CPAccentID.crimson.light, isLight: true)

    /// Name and value of every token, for the tests.
    var all: [(name: String, token: CPToken)] {
        [
            ("backdrop", backdrop),
            ("bg", bg),
            ("surface", surface),
            ("surface2", surface2),
            ("surface3", surface3),
            ("surface4", surface4),
            ("overlay", overlay),
            ("solid", solid),
            ("field", field),
            ("lineSoft", lineSoft),
            ("line", line),
            ("lineStrong", lineStrong),
            ("ink", ink),
            ("inkDim", inkDim),
            ("inkFaint", inkFaint),
            ("inkGhost", inkGhost),
            ("focus", focus),
            ("ok", ok),
            ("okSoft", okSoft),
            ("okMuted", okMuted),
            ("warn", warn),
            ("warnSoft", warnSoft),
            ("warnMuted", warnMuted),
            ("bad", bad),
            ("badSoft", badSoft),
            ("badMuted", badMuted),
            ("info", info),
            ("infoSoft", infoSoft),
            ("infoMuted", infoMuted),
            ("danger", danger),
            ("dangerHover", dangerHover),
            ("dangerLine", dangerLine),
            ("onDanger", onDanger),
            ("console", console),
            ("consoleLine", consoleLine),
            ("consoleInk", consoleInk),
            ("consoleDim", consoleDim),
            ("consoleFaint", consoleFaint),
            ("consoleOk", consoleOk),
            ("consoleWarn", consoleWarn),
            ("consoleBad", consoleBad),
            ("consoleAccent", consoleAccent),
            ("chart", chart),
            ("accent", accents.accent),
            ("accentHover", accents.accentHover),
            ("accentPress", accents.accentPress),
            ("accentSoft", accents.accentSoft),
            ("accentMuted", accents.accentMuted),
            ("onAccent", accents.onAccent),
        ]
    }
}

/// The accent colours people can choose from. Crimson is the default.
enum CPAccentID: String, CaseIterable, Identifiable, Sendable {
    case crimson, neutral, purple, blue, teal, green, yellow, orange, pink
    var id: String { rawValue }
    var label: String {
        switch self {
        case .crimson: "Crimson"
        case .neutral: "Neutral"
        case .purple: "Purple"
        case .blue: "Blue"
        case .teal: "Teal"
        case .green: "Green"
        case .yellow: "Yellow"
        case .orange: "Orange"
        case .pink: "Pink"
        }
    }
    var dark: CPAccentShades {
        switch self {
        case .crimson: CPAccentShades(accent: CPToken(0xC83246), accentHover: CPToken(0xB42D3F), accentPress: CPToken(0xA02838), accentSoft: CPToken(0xF0707F), accentMuted: CPToken(0xC83246, 0.18), onAccent: CPToken(0xFFFFFF))
        case .neutral: CPAccentShades(accent: CPToken(0xFFFFFF), accentHover: CPToken(0xE4E4E7), accentPress: CPToken(0xC9C9CE), accentSoft: CPToken(0xFFFFFF), accentMuted: CPToken(0xFFFFFF, 0.16), onAccent: CPToken(0x000000))
        case .purple: CPAccentShades(accent: CPToken(0x8652FF), accentHover: CPToken(0x9263FF), accentPress: CPToken(0x9E75FF), accentSoft: CPToken(0xA984FF), accentMuted: CPToken(0x8652FF, 0.18), onAccent: CPToken(0x000000))
        case .blue: CPAccentShades(accent: CPToken(0x0A84FF), accentHover: CPToken(0x2290FF), accentPress: CPToken(0x3B9DFF), accentSoft: CPToken(0x409FFF), accentMuted: CPToken(0x0A84FF, 0.18), onAccent: CPToken(0x000000))
        case .teal: CPAccentShades(accent: CPToken(0x30B0C7), accentHover: CPToken(0x45B8CD), accentPress: CPToken(0x59C0D2), accentSoft: CPToken(0x45B8CD), accentMuted: CPToken(0x30B0C7, 0.18), onAccent: CPToken(0x000000))
        case .green: CPAccentShades(accent: CPToken(0x30D158), accentHover: CPToken(0x45D669), accentPress: CPToken(0x59DA79), accentSoft: CPToken(0x30D158), accentMuted: CPToken(0x30D158, 0.18), onAccent: CPToken(0x000000))
        case .yellow: CPAccentShades(accent: CPToken(0xFFB020), accentHover: CPToken(0xFFB836), accentPress: CPToken(0xFFC04D), accentSoft: CPToken(0xFFB020), accentMuted: CPToken(0xFFB020, 0.18), onAccent: CPToken(0x000000))
        case .orange: CPAccentShades(accent: CPToken(0xFF6A14), accentHover: CPToken(0xFF792C), accentPress: CPToken(0xFF8843), accentSoft: CPToken(0xFF8843), accentMuted: CPToken(0xFF6A14, 0.18), onAccent: CPToken(0x000000))
        case .pink: CPAccentShades(accent: CPToken(0xFF375F), accentHover: CPToken(0xFF4B6F), accentPress: CPToken(0xFF5F7F), accentSoft: CPToken(0xFF6584), accentMuted: CPToken(0xFF375F, 0.18), onAccent: CPToken(0x000000))
        }
    }
    var light: CPAccentShades {
        switch self {
        case .crimson: CPAccentShades(accent: CPToken(0xC83246), accentHover: CPToken(0xB42D3F), accentPress: CPToken(0xA02838), accentSoft: CPToken(0x962634), accentMuted: CPToken(0xC83246, 0.12), onAccent: CPToken(0xFFFFFF))
        case .neutral: CPAccentShades(accent: CPToken(0x1D1D1F), accentHover: CPToken(0x3A3A3D), accentPress: CPToken(0x000000), accentSoft: CPToken(0x1D1D1F), accentMuted: CPToken(0x000000, 0.1), onAccent: CPToken(0xFFFFFF))
        case .purple: CPAccentShades(accent: CPToken(0x8652FF), accentHover: CPToken(0x9263FF), accentPress: CPToken(0x9E75FF), accentSoft: CPToken(0x5E39B2), accentMuted: CPToken(0x8652FF, 0.12), onAccent: CPToken(0x000000))
        case .blue: CPAccentShades(accent: CPToken(0x0A84FF), accentHover: CPToken(0x2290FF), accentPress: CPToken(0x3B9DFF), accentSoft: CPToken(0x0653A1), accentMuted: CPToken(0x0A84FF, 0.12), onAccent: CPToken(0x000000))
        case .teal: CPAccentShades(accent: CPToken(0x30B0C7), accentHover: CPToken(0x45B8CD), accentPress: CPToken(0x59C0D2), accentSoft: CPToken(0x195D69), accentMuted: CPToken(0x30B0C7, 0.12), onAccent: CPToken(0x000000))
        case .green: CPAccentShades(accent: CPToken(0x30D158), accentHover: CPToken(0x45D669), accentPress: CPToken(0x59DA79), accentSoft: CPToken(0x17642A), accentMuted: CPToken(0x30D158, 0.12), onAccent: CPToken(0x000000))
        case .yellow: CPAccentShades(accent: CPToken(0xFFB020), accentHover: CPToken(0xFFB836), accentPress: CPToken(0xFFC04D), accentSoft: CPToken(0x6E4C00), accentMuted: CPToken(0xFFB020, 0.12), onAccent: CPToken(0x000000))
        case .orange: CPAccentShades(accent: CPToken(0xFF6A14), accentHover: CPToken(0xFF792C), accentPress: CPToken(0xFF8843), accentSoft: CPToken(0x8F3B0B), accentMuted: CPToken(0xFF6A14, 0.12), onAccent: CPToken(0x000000))
        case .pink: CPAccentShades(accent: CPToken(0xFF375F), accentHover: CPToken(0xFF4B6F), accentPress: CPToken(0xFF5F7F), accentSoft: CPToken(0x9C223A), accentMuted: CPToken(0xFF375F, 0.12), onAccent: CPToken(0x000000))
        }
    }
}

/// The active theme's colours, read as `CPColor.ink`. `palette` itself is in `CPTheme.swift`.
enum CPColor {
    static var backdrop: Color { palette.backdrop.color }
    static var surface2: Color { palette.surface2.color }
    static var surface3: Color { palette.surface3.color }
    static var surface4: Color { palette.surface4.color }
    static var overlay: Color { palette.overlay.color }
    static var solid: Color { palette.solid.color }
    static var field: Color { palette.field.color }
    static var lineSoft: Color { palette.lineSoft.color }
    static var line: Color { palette.line.color }
    static var lineStrong: Color { palette.lineStrong.color }
    static var ink: Color { palette.ink.color }
    static var inkDim: Color { palette.inkDim.color }
    static var inkFaint: Color { palette.inkFaint.color }
    static var inkGhost: Color { palette.inkGhost.color }
    static var focus: Color { palette.focus.color }
    static var ok: Color { palette.ok.color }
    static var okSoft: Color { palette.okSoft.color }
    static var okMuted: Color { palette.okMuted.color }
    static var warn: Color { palette.warn.color }
    static var warnSoft: Color { palette.warnSoft.color }
    static var warnMuted: Color { palette.warnMuted.color }
    static var bad: Color { palette.bad.color }
    static var badSoft: Color { palette.badSoft.color }
    static var badMuted: Color { palette.badMuted.color }
    static var info: Color { palette.info.color }
    static var infoSoft: Color { palette.infoSoft.color }
    static var infoMuted: Color { palette.infoMuted.color }
    static var danger: Color { palette.danger.color }
    static var dangerHover: Color { palette.dangerHover.color }
    static var dangerLine: Color { palette.dangerLine.color }
    static var onDanger: Color { palette.onDanger.color }
    static var console: Color { palette.console.color }
    static var consoleLine: Color { palette.consoleLine.color }
    static var consoleInk: Color { palette.consoleInk.color }
    static var consoleDim: Color { palette.consoleDim.color }
    static var consoleFaint: Color { palette.consoleFaint.color }
    static var consoleOk: Color { palette.consoleOk.color }
    static var consoleWarn: Color { palette.consoleWarn.color }
    static var consoleBad: Color { palette.consoleBad.color }
    static var consoleAccent: Color { palette.consoleAccent.color }
    static var chart: Color { palette.chart.color }
    static var accent: Color { palette.accents.accent.color }
    static var accentHover: Color { palette.accents.accentHover.color }
    static var accentPress: Color { palette.accents.accentPress.color }
    static var accentSoft: Color { palette.accents.accentSoft.color }
    static var accentMuted: Color { palette.accents.accentMuted.color }
    static var onAccent: Color { palette.accents.onAccent.color }
}
