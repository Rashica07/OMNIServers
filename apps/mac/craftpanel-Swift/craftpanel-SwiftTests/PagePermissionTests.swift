import XCTest
@testable import craftpanel_Swift

/// The questions asked before something new is allowed: once, only on a press, and never after a yes.
@MainActor
final class PagePermissionTests: XCTestCase {
    private let all: [PageAsk] = [.playit(server: "Sky"), .routerPort(25565), .otherDevices, .lidClosed]

    private func fresh() -> PagePermission { PagePermission(defaults: TunnelPermission.scratchDefaults("omni.tests.page.\(UUID().uuidString)")) }

    func testAsksTheFirstTimeAndDoesNothingUntilAllowed() {
        for ask in all {
            var done = 0
            let grant = fresh().request(ask) { done += 1 }
            XCTAssertNotNil(grant, ask.key)
            XCTAssertEqual(done, 0, "nothing may happen while the question is up: \(ask.key)")
        }
    }

    func testAllowDoesItAndIsRemembered() {
        let p = fresh()
        var done = 0
        p.request(.otherDevices) { done += 1 }?.allow()
        XCTAssertEqual(done, 1)
        XCTAssertNil(p.request(.otherDevices) { done += 1 })
        XCTAssertEqual(done, 2)
    }

    func testANoIsNotRemembered() {
        let p = fresh()
        _ = p.request(.lidClosed) {}   // closed without "Allow"
        XCTAssertNotNil(p.request(.lidClosed) {})
    }

    func testTurnedOnBeforeCountsAsAllowed() {
        let p = fresh()
        p.allow(.playit(server: "Sky"))
        XCTAssertNil(p.request(.playit(server: "Other")) {}, "one yes counts for every server")
    }

    func testEachRouterPortIsAskedByName() {
        let p = fresh()
        p.allow(.routerPort(25565))
        XCTAssertNotNil(p.request(.routerPort(19132)) {})
        XCTAssertEqual(PageAsk.routerPort(25565).title, "Open port 25565 on your router?")
    }

    func testEveryQuestionIsAQuestion() {
        for ask in all {
            XCTAssertTrue(ask.title.hasSuffix("?"), ask.title)
            XCTAssertFalse(ask.message.isEmpty)
        }
    }
}
