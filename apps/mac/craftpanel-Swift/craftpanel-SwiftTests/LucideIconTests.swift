import AppKit
import XCTest
@testable import craftpanel_Swift

/// The app draws the Lucide icons the Windows and Linux app draws, from its own asset catalog, and none of
/// Apple's. A missing icon shows as nothing at all, so these tests read the sources and check every name.
final class LucideIconTests: XCTestCase {
    /// Places that may keep an Apple symbol. An entry is a piece of "Views/File.swift: the line of code",
    /// so it can name a whole file or one line. Say why next to each one.
    private static let appleSymbolsAllowed: [String] = []

    func testEveryIconOfTheDesktopAppIsInTheAssetCatalog() throws {
        let names = try iconNames()
        XCTAssertGreaterThan(names.count, 100)
        for name in names.sorted() {
            guard let image = NSImage(named: "Lucide/\(name)") else {
                XCTFail("Lucide/\(name) is missing: run scripts/gen_icons.swift")
                continue
            }
            XCTAssertTrue(image.isTemplate, "\(name) can't take a colour")
        }
    }

    func testNoAppleSymbolCallsAreLeft() throws {
        let found = try appLines().filter { $0.code.contains(#/\bsystem(?:Name|Image|SymbolName)\s*:/#) && !isAllowed($0) }
        XCTAssertTrue(found.isEmpty, "Use `icon:` with a Lucide name instead:\n" + found.map(\.place).joined(separator: "\n"))
    }

    /// Names also travel as plain strings (enum cases, tuples, helper arguments), where no label gives them away.
    /// Names both sets share ("map", "trash") are fine, and "network" is also the id of a help page.
    func testNoAppleSymbolNamesAreLeft() throws {
        let map = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: Self.macFolder.appending(path: "scripts/icon-map.json")))
        let names = try iconNames()
        let apple = Set(map.keys.filter { !names.contains($0) && $0 != "network" })
        XCTAssertFalse(apple.isEmpty)
        let found = try appLines().filter { !apple.isDisjoint(with: literals($0.code)) && !isAllowed($0) }
        XCTAssertTrue(found.isEmpty, "Apple symbol names, see scripts/icon-map.json:\n" + found.map(\.place).joined(separator: "\n"))
    }

    func testEveryIconUsedInTheAppExists() throws {
        let names = try iconNames()
        var used = 0
        for line in try appLines() where !isAllowed(line) {
            // The value after `icon:` or `symbol:`, up to the next argument: a name, a default, or both sides of a "? :".
            for match in line.code.matches(of: #/\b(?:icon|symbol)\s*:\s*((?:"[^"]*"|\([^()]*\)|[^",()])*)/#) {
                for name in literals(String(match.1)) {
                    used += 1
                    XCTAssertTrue(names.contains(name), "No icon \"\(name)\": \(line.place)")
                }
            }
        }
        for (file, text) in try appSources() {
            // `var symbol: String { switch self { case .map: "map" … } }`
            for match in text.matches(of: #/var \w*(?:[sS]ymbol|[iI]con|[gG]lyph)\s*:\s*String\s*\{/#) {
                for name in literals(block(in: text, from: match.range.upperBound)) {
                    used += 1
                    XCTAssertTrue(names.contains(name), "No icon \"\(name)\" in \(file)")
                }
            }
        }
        XCTAssertGreaterThan(used, 100, "The search found too little to mean anything")
    }

    // MARK: Reading the sources

    private struct Line {
        let file: String, number: Int, code: String
        var place: String { "\(file):\(number): \(code)" }
    }

    /// apps/mac/craftpanel-Swift
    private static let macFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private func iconNames() throws -> Set<String> {
        let controls = Self.macFolder.deletingLastPathComponent().deletingLastPathComponent().appending(path: "desktop/src/CraftPanel.App/Controls")
        return try ["IconData.cs", "IconDataExtra.cs"].reduce(into: []) { names, file in
            let text = try String(contentsOf: controls.appending(path: file), encoding: .utf8)
            names.formUnion(text.matches(of: #/\["([^"]+)"\]\s*=/#).map { String($0.1) })
        }
    }

    /// Every Swift file of the app, by its path inside the source folder.
    private func appSources() throws -> [(file: String, text: String)] {
        let root = Self.macFolder.appending(path: "craftpanel-Swift")
        let files = try FileManager.default.subpathsOfDirectory(atPath: root.path).filter { $0.hasSuffix(".swift") }.sorted()
        XCTAssertGreaterThan(files.count, 50)
        return try files.map { ($0, try String(contentsOf: root.appending(path: $0), encoding: .utf8)) }
    }

    private func appLines() throws -> [Line] {
        try appSources().flatMap { file, text in
            text.components(separatedBy: "\n").enumerated().compactMap { index, line in
                let code = line.trimmingCharacters(in: .whitespaces)
                return code.hasPrefix("//") ? nil : Line(file: file, number: index + 1, code: code)
            }
        }
    }

    private func isAllowed(_ line: Line) -> Bool {
        Self.appleSymbolsAllowed.contains { "\(line.file): \(line.code)".contains($0) }
    }

    /// The strings in a piece of code, without the ones it only compares with.
    private func literals(_ code: String) -> [String] {
        code.matches(of: #/([=!]=\s*)?"([^"]*)"/#).filter { $0.1 == nil }.map { String($0.2) }
    }

    /// The text up to the brace that closes the one just before `start`.
    private func block(in text: String, from start: String.Index) -> String {
        var depth = 1, end = start
        while end < text.endIndex {
            if text[end] == "{" { depth += 1 }
            if text[end] == "}" { depth -= 1; if depth == 0 { break } }
            end = text.index(after: end)
        }
        return String(text[start..<end])
    }
}
