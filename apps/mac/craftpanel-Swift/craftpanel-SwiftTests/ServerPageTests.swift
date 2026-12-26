import XCTest
@testable import craftpanel_Swift

/// The same tables as `ServerPageTests.cs` in the Windows/Linux app.
final class ServerPageTests: XCTestCase {
    func testLayout() {
        let cases: [(CGFloat, Bool, Bool, Bool)] = [
            (900, true, true, true), (896, true, true, true), (895, true, true, false), (696, true, true, false),
            (695, true, false, false), (623, true, false, false), (623, false, false, false), (696, false, true, false), (1200, false, true, false),
        ]
        for (width, running, names, players) in cases {
            XCTAssertEqual(ServerPage.layout(width: width, running: running), .init(railNames: names, players: players), "\(width) \(running)")
        }
    }

    func testPowerButton() {
        let cases: [(ServerStatus, String, String?, Bool, Bool)] = [
            (.stopped, "Start", "play", true, false), (.crashed, "Start", "play", true, false), (.unknown, "Start", "play", true, false),
            (.starting, "Stop", "stop", false, false), (.running, "Stop", "stop", false, false), (.stopping, "Stopping…", nil, false, true),
        ]
        for (status, word, icon, primary, busy) in cases {
            XCTAssertEqual(ServerPage.power(status), .init(word: word, icon: icon, primary: primary, busy: busy), "\(status)")
        }
    }

    /// Minecraft's severity words decide the colour, the same in both apps.
    func testSeverity() {
        let cases: [(String, LogLine.Stream, ConsoleLineStyle.Severity)] = [
            ("[1] [Server thread/INFO]: a", .stdout, .info), ("[1] [Server thread/WARN]: a", .stdout, .warn), ("[x WARN] a", .stdout, .warn),
            ("[1] [Server thread/ERROR]: a", .stdout, .error), ("[1] [main/FATAL]: a", .stdout, .error), ("SEVERE: a", .stdout, .error),
            ("at java.base/x", .stderr, .error), ("> say hi", .system, .system),
        ]
        for (text, stream, want) in cases { XCTAssertEqual(ConsoleLineStyle.severity(of: text, stream: stream), want, text) }
        XCTAssertEqual(ConsoleLineStyle.splitPrefix("[12:00:00] [Server thread/INFO]: Done").0, "[12:00:00] [Server thread/INFO]: ")
    }
}
