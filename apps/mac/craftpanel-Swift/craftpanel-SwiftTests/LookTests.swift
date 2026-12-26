import AppKit
import SwiftUI
import XCTest
@testable import craftpanel_Swift

extension ThemeStore {
    /// A fresh store with its own settings, so a test never reads or changes the theme saved on this Mac.
    @discardableResult
    static func useScratch(theme: String? = nil, accent: String? = nil) -> UserDefaults {
        let name = "cp-look-tests"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        if let theme { defaults.set(theme, forKey: "cp.theme") }
        if let accent { defaults.set(accent, forKey: "cp.accent") }
        shared = ThemeStore(defaults: defaults)
        return defaults
    }
}

/// The design system: the same colours, font and pictures as the Windows and Linux app, and glass painted once.
/// That every text is readable is checked over there (`LookTests.cs`), on the same values and the same picture.
@MainActor
final class LookTests: XCTestCase {
    private static let mac = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private static let repo = mac.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    override func setUp() async throws { ThemeStore.useScratch(); CPPaletteBox.shared.glass = true }
    override func tearDown() async throws { ThemeStore.useScratch() }

    // MARK: The same values as Windows and Linux

    private struct Tokens: Decodable {
        struct Accent: Decodable { let label: String, dark: [String: String], light: [String: String] }
        let themes: [String: [String: String]], fixed: [String: String], accents: [String: Accent]
    }

    /// "#0C0E14 86%"
    private func token(_ text: String) throws -> CPToken {
        let parts = text.split(separator: " ")
        let rgb = try XCTUnwrap(UInt32(parts[0].dropFirst(), radix: 16), text)
        return try CPToken(rgb, parts.count > 1 ? XCTUnwrap(Double(parts[1].dropLast()), text) / 100 : 1)
    }

    private func check(_ palette: CPPalette, _ wanted: [String: String], _ what: String) throws -> Int {
        let ours = Dictionary(uniqueKeysWithValues: palette.all.map { ($0.name, $0.token) })
        for (name, text) in wanted where name != "_about" {
            let mine = try XCTUnwrap(ours[name], "\(name) is missing in the \(what) theme"), want = try token(text)
            XCTAssertEqual(mine.rgb, want.rgb, "\(what) \(name)")
            XCTAssertEqual(mine.alpha, want.alpha, accuracy: 0.0001, "\(what) \(name)")
        }
        return wanted.count
    }

    func testEveryColourMatchesTheSharedFile() throws {
        let data = try Data(contentsOf: Self.repo.appending(path: "docs/design-tokens.json"))
        // The notes ("_about") in the accent list are text, the accents are objects.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["accents"] = (json["accents"] as? [String: Any])?.filter { $0.value is [String: Any] }
        let tokens = try JSONDecoder().decode(Tokens.self, from: JSONSerialization.data(withJSONObject: json))
        var seen = 0
        for theme in CPThemeID.allCases {
            seen += try check(theme.palette(), XCTUnwrap(tokens.themes[theme.rawValue]), theme.rawValue)
            seen += try check(theme.palette(), tokens.fixed, theme.rawValue)
        }
        XCTAssertGreaterThan(seen, 60)
        XCTAssertEqual(Set(tokens.accents.keys), Set(CPAccentID.allCases.map(\.rawValue)))
        for accent in CPAccentID.allCases {
            let want = try XCTUnwrap(tokens.accents[accent.rawValue])
            XCTAssertEqual(accent.label, want.label)
            _ = try check(CPThemeID.dark.palette(accent), want.dark, "dark \(accent)")
            _ = try check(CPThemeID.light.palette(accent), want.light, "light \(accent)")
        }
    }

    func testFontAndPicturesAreTheSameFilesAsOnWindowsAndLinux() throws {
        let ours = Self.mac.appending(path: "craftpanel-Swift/Resources"), theirs = Self.repo.appending(path: "apps/desktop/src/CraftPanel.App/Assets")
        for (mine, other) in ["Allo-Regular.ttf", "Allo-Medium.ttf", "Allo-SemiBold.ttf", "Allo-Bold.ttf"].map({ ($0, "Fonts/\($0)") })
            + ["backdrop-dark.jpg", "backdrop-light.jpg", "mark.png"].map({ ($0, $0) }) {
            XCTAssertEqual(try Data(contentsOf: ours.appending(path: mine)), try Data(contentsOf: theirs.appending(path: other)), mine)
            XCTAssertNotNil(Bundle.main.url(forResource: mine, withExtension: nil), "\(mine) is not in the app")
        }
    }

    func testTheFontLoadsInFourWeights() {
        _ = CPFont.text()
        for (weight, name) in [(Font.Weight.regular, "Allo-Regular"), (.medium, "Allo-Medium"), (.semibold, "Allo-SemiBold"), (.bold, "Allo-Bold")] {
            XCTAssertEqual("Allo-\(CPFont.cut(for: weight))", name)
            XCTAssertNotNil(NSFont(name: name, size: 12), name)
        }
    }

    // MARK: Saved choices

    func testSavedChoicesStillWork() {
        let cases: [(String?, String?, CPThemeID, CPAccentID)] = [
            (nil, nil, .dark, .crimson), ("dark", nil, .dark, .crimson), ("light", nil, .light, .crimson),
            ("midnight", nil, .dark, .blue), ("sunset", nil, .dark, .yellow), ("midnight", "pink", .dark, .pink),
            ("light", "teal", .light, .teal), ("dark", "not-a-colour", .dark, .crimson), ("not-a-theme", "green", .dark, .green),
        ]
        for (theme, accent, wantTheme, wantAccent) in cases {
            let got = ThemeStore.resolve(theme: theme, accent: accent)
            XCTAssertEqual(got.0, wantTheme, "\(theme ?? "nil") \(accent ?? "nil")")
            XCTAssertEqual(got.1, wantAccent, "\(theme ?? "nil") \(accent ?? "nil")")
        }
    }

    func testPickingALookAppliesItAndSavesIt() {
        let defaults = ThemeStore.useScratch(theme: "midnight")
        XCTAssertEqual(CPColor.palette, CPThemeID.dark.palette(.blue))
        ThemeStore.shared.set(.light)   // the theme changes, the blue stays
        XCTAssertEqual(CPColor.palette, CPThemeID.light.palette(.blue))
        ThemeStore.shared.set(.teal)
        XCTAssertEqual(CPColor.palette, CPThemeID.light.palette(.teal))
        XCTAssertEqual(defaults.string(forKey: "cp.theme"), "light")
        XCTAssertEqual(defaults.string(forKey: "cp.accent"), "teal")
        let again = ThemeStore(defaults: defaults)
        XCTAssertEqual(again.theme, .light); XCTAssertEqual(again.accent, .teal)
    }

    // MARK: Glass

    /// Two see-through panes on top of each other would hide the picture, so each is painted in one place.
    func testThePanesArePaintedOnce() throws {
        let root = Self.mac.appending(path: "craftpanel-Swift")
        var sidebar = 0, content = 0, direct: [String] = []
        for file in try FileManager.default.subpathsOfDirectory(atPath: root.path) where file.hasSuffix(".swift") {
            let text = try String(contentsOf: root.appending(path: file), encoding: .utf8)
            sidebar += text.components(separatedBy: "cpPane(.sidebar)").count - 1
            content += text.components(separatedBy: "cpPane(.content)").count - 1
            if !["Views/GlassPane.swift", "Core/DesignTokens.swift"].contains(file), text.contains(#/(?:CPColor|palette|\bp)\.(?:bg|surface)\b/#) { direct.append(file) }
        }
        XCTAssertEqual(sidebar, 1); XCTAssertEqual(content, 1)
        XCTAssertEqual(direct, [])
    }

    func testWithoutGlassThePanesAreSolid() {
        CPPaletteBox.shared.glass = false
        XCTAssertEqual(CPPane.sidebar.fill, CPColor.palette.solid.color)
        XCTAssertEqual(CPPane.content.fill, CPColor.palette.solid.color)
        CPPaletteBox.shared.glass = true
        XCTAssertEqual(CPPane.sidebar.fill, CPColor.palette.surface.color)
        XCTAssertEqual(CPPane.content.fill, CPColor.palette.bg.color)
    }

    // MARK: Changing the look while the app is open

    private func window<V: View>(_ view: V) -> NSWindow {
        let host = NSHostingView(rootView: view.frame(width: 760, height: 520))
        host.frame = CGRect(x: 0, y: 0, width: 760, height: 520)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.isReleasedWhenClosed = false
        return window
    }

    private func picture(_ window: NSWindow) throws -> Data {
        let host = try XCTUnwrap(window.contentView)
        window.appearance = NSAppearance(named: CPColor.palette.isLight ? .aqua : .darkAqua)
        for _ in 0..<4 { host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.15)) }
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        return try XCTUnwrap(rep.representation(using: .png, properties: [:]))
    }

    /// The editor and the settings page redraw by themselves: the same picture as opening them in the new look.
    func testChangingTheLookLiveIsTheSameAsStartingWithIt() throws {
        func screens() -> [(String, AnyView)] {
            [("editor", AnyView(SyntaxTextView(text: .constant("# comment\nmotd=Hello\nmax-players=20\n"), lang: .properties).background(CPBackdrop()))),
             ("settings", AnyView(AppSettingsView(tab: .about).cpPane(.content).padding(CPPane.inset).background(CPBackdrop())))]
        }
        for (index, (name, view)) in screens().enumerated() {
            ThemeStore.useScratch()
            let live = window(view), before = try picture(live)
            ThemeStore.shared.set(.light); ThemeStore.shared.set(.teal)
            let after = try picture(live)
            let fresh = try picture(window(screens()[index].1))
            if let dir = ProcessInfo.processInfo.environment["CP_SNAPSHOT_DIR"] {
                for (kind, data) in [("after", after), ("fresh", fresh)] { try data.write(to: URL(fileURLWithPath: dir).appending(path: "live-\(name)-\(kind).png")) }
            }
            XCTAssertNotEqual(before, after, "\(name) did not change")
            XCTAssertEqual(after, fresh, "\(name) keeps something of the old look")
        }
    }
}
