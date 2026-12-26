import XCTest
@testable import craftpanel_Swift

/// The delete and restore questions: what they ask, and that the Windows/Linux app asks the same.
final class QuestionsTests: XCTestCase {
    private let all: [Question] = [.restoreBackup, .deleteBackup, .restoreSnapshot(wholeServer: true), .restoreSnapshot(wholeServer: false),
                                   .deleteSnapshot, .deleteWorld("Sky"), .deleteFile("a.txt"), .removeMod("Sodium"), .removeAddon("Chunky"), .removeCrossplay]

    func testEveryQuestionIsAQuestionWithAVerb() {
        for q in all {
            XCTAssertTrue(q.title.hasSuffix("?"), q.title)
            XCTAssertFalse(q.message.isEmpty, q.title)
            XCTAssertNotEqual(q.verb, "OK", q.title)
        }
    }

    func testNamesTheThing() {
        XCTAssertEqual(Question.deleteWorld("Sky").title, "Delete “Sky”?")
        XCTAssertEqual(Question.removeMod("Sodium").title, "Remove Sodium?")
    }

    /// Reads the Windows/Linux sources: a word changed on one side only fails here.
    func testTheWindowsAppAsksInTheSameWords() throws {
        let apps = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../..").standardizedFileURL
        let folder = apps.appending(path: "desktop/src/CraftPanel.App/ViewModels")
        let code = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "cs" }.map { try String(contentsOf: $0, encoding: .utf8) }.joined()
        for q in all {
            XCTAssertTrue(code.contains(q.message), "Windows/Linux doesn't say: \(q.message)")
            XCTAssertTrue(code.contains("\"\(q.verb)\""), "Windows/Linux has no \(q.verb) button")
        }
    }

    /// The router question is on both apps.
    func testTheWindowsAppAsksAboutTheRouterInTheSameWords() throws {
        let apps = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../..").standardizedFileURL
        let code = try String(contentsOf: apps.appending(path: "desktop/src/CraftPanel.Core/Network/PortPermission.cs"), encoding: .utf8)
        XCTAssertTrue(code.contains(PageAsk.routerPort(25565).message))
    }

    /// Preset buttons share the width in rows of at most three, never one long row of cut-off names.
    func testPresetButtonsSplitIntoEvenRows() {
        for n in 0...13 {
            let rows = PortRulesCard.rows(Array(0..<n))
            XCTAssertEqual(rows.flatMap { $0 }, Array(0..<n))
            XCTAssertTrue(rows.allSatisfy { (1...3).contains($0.count) })
            XCTAssertLessThanOrEqual((rows.map(\.count).max() ?? 0) - (rows.map(\.count).min() ?? 0), 1)
        }
        XCTAssertEqual(PortRulesCard.rows(Array(0..<9)).map(\.count), [3, 3, 3])
    }
}
