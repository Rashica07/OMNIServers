import XCTest
@testable import craftpanel_Swift

/// The Windows/Linux app has the same cases for a pressed button (`PermissionTests.cs`). Change both.
final class PermissionRulesTests: XCTestCase {
    typealias S = PermissionRules.State

    func testWhenAServerIsRunning() {
        let table: [(String, S, Bool, Bool, PermissionRules.Step)] = [
            // what,                                    state,                                   once,  refused, expected
            ("never touched: ask",                      S(),                                     false, false, .ask),
            ("switched on before the question existed", S(automatic: true),                      false, false, .go),
            ("switched off: never asks",                S(automatic: false),                     false, false, .stay),
            ("allowed",                                 S(answer: .allow),                       false, false, .go),
            ("allowed, but not by itself",              S(answer: .allow, automatic: false),     false, false, .stay),
            ("refused twice",                           S(answer: .deny, refusals: 2),           false, false, .stay),
            ("refused once, same launch",               S(refusals: 1),                          false, true,  .stay),
            ("refused once, next launch",               S(refusals: 1),                          false, false, .ask),
            ("only this time",                          S(),                                     true,  false, .go),
        ]
        for (what, s, once, refused, expected) in table {
            XCTAssertEqual(PermissionRules.whenRunning(s, once: once, refusedThisLaunch: refused), expected, what)
        }
    }

    func testWhenTheButtonIsPressed() {
        let table: [(String, S, Bool, PermissionRules.Step)] = [
            ("never touched: ask",                      S(),                                 false, .ask),
            ("automatic off is no refusal: ask",        S(automatic: false),                 false, .ask),
            ("allowed",                                 S(answer: .allow),                   false, .go),
            ("allowed, automatic off",                  S(answer: .allow, automatic: false), false, .go),
            ("switched on before the question existed", S(automatic: true),                  false, .go),
            ("refused once: ask again",                 S(refusals: 1),                      false, .ask),
            ("refused twice",                           S(answer: .deny, refusals: 2),       false, .stay),
            ("only this time",                          S(),                                 true,  .go),
        ]
        for (what, s, once, expected) in table { XCTAssertEqual(PermissionRules.whenPressed(s, once: once), expected, what) }
    }

    func testAnswers() {
        XCTAssertEqual(PermissionRules.after(.allow, S(refusals: 1)), S(answer: .allow))
        XCTAssertEqual(PermissionRules.after(.allow, S(automatic: false)), S(answer: .allow, automatic: false), "Allow leaves the switch as it was")
        XCTAssertEqual(PermissionRules.after(.once, S()), S(), "only this time is not remembered")
        let first = PermissionRules.after(.deny, S())
        XCTAssertEqual(first, S(refusals: 1))
        XCTAssertEqual(PermissionRules.after(.deny, first), S(answer: .deny, refusals: 2))
    }

    func testTheSwitch() {
        XCTAssertEqual(PermissionRules.afterSwitch(true, S(answer: .deny, refusals: 2)), S(answer: .allow, automatic: true))
        XCTAssertEqual(PermissionRules.afterSwitch(false, S(answer: .allow, automatic: true)), S(automatic: false), "off forgets the answer, so the button asks")
        XCTAssertFalse(S().opensByItself, "nothing opens before an answer, so the switch must not show on")
        XCTAssertTrue(S(automatic: true).opensByItself)
        XCTAssertFalse(S(answer: .allow, automatic: false).opensByItself)
    }
}

@MainActor
final class TunnelPermissionTests: XCTestCase {
    private var defaults: UserDefaults!
    private var closed: [UUID] = []
    private var opened = 0
    private let a = UUID(), b = UUID()

    override func setUp() async throws { defaults = TunnelPermission.scratchDefaults("omni.tests.permission"); closed = []; opened = 0 }

    /// A launch of the app: same saved answers, nothing else. It never starts a real tunnel.
    private func launch() -> TunnelPermission {
        let p = TunnelPermission(defaults: defaults)
        p.busy = { false }
        p.close = { [weak self] in self?.closed.append($0) }
        return p
    }
    private func run(_ p: TunnelPermission, _ id: UUID) { p.serverRunning(id, name: "S") { self.opened += 1 } }
    private func press(_ p: TunnelPermission, _ id: UUID) { p.pressed(id, name: "S") { self.opened += 1 } }

    func testNothingOpensUntilAnswered() {
        let p = launch()
        run(p, a)
        XCTAssertEqual(opened, 0)
        XCTAssertEqual(p.question?.serverID, a)
        p.answer(.allow)
        XCTAssertEqual(opened, 1)
        XCTAssertNil(p.question)
        run(launch(), b)
        XCTAssertEqual(opened, 2, "remembered for every server and after a restart")
    }

    func testReopeningPagesDoesNotUseUpBothRefusals() {
        let p = launch()
        run(p, a); p.answer(.deny)
        for _ in 0..<5 { run(p, a); run(p, b) }
        XCTAssertNil(p.question)
        XCTAssertEqual(p.state.refusals, 1)
        let next = launch()
        run(next, a)
        XCTAssertNotNil(next.question, "one more chance at the next launch")
        next.answer(.deny)
        let third = launch()
        run(third, a)
        XCTAssertNil(third.question)
        XCTAssertTrue(third.blocked(a))
        press(third, a)
        XCTAssertNil(third.question)
        XCTAssertEqual(opened, 0)
        third.setAutomatic(true)
        XCTAssertFalse(third.blocked(a))
        run(third, a)
        XCTAssertEqual(opened, 1)
    }

    func testOnlyThisTimeEndsWhenTheServerStops() {
        let p = launch()
        run(p, a); p.answer(.once)
        XCTAssertEqual(opened, 1)
        run(p, a)
        XCTAssertEqual(opened, 2, "still allowed while it runs")
        p.serverStopped(a)
        XCTAssertEqual(closed, [a])
        run(p, a)
        XCTAssertNotNil(p.question, "the next start asks again")
    }

    func testOnlyThisTimeClosesEvenWithTheSwitchOff() {
        let p = launch()
        p.setAutomatic(false)
        press(p, a); p.answer(.once)
        XCTAssertEqual(opened, 1)
        p.serverStopped(a)
        XCTAssertEqual(closed, [a])
        let q = launch()
        run(q, b)
        q.answer(.once); q.setAutomatic(false); q.serverStopped(b)
        XCTAssertEqual(closed, [a])
    }

    func testAllowedByHandSurvivesARestart() {
        let p = launch()
        p.setAutomatic(false)
        press(p, a); p.answer(.allow)
        p.serverStopped(a)
        XCTAssertEqual(closed, [], "the address stays the same across a restart, as before")
        XCTAssertFalse(p.state.opensByItself)
    }

    func testStoppedByHandDoesNotComeBackByItself() {
        let p = launch()
        run(p, a); p.answer(.allow)
        p.stoppedByHand(a)
        XCTAssertEqual(closed, [a])
        run(p, a)
        XCTAssertEqual(opened, 1)
        p.serverStopped(a); run(p, a)
        XCTAssertEqual(opened, 2, "the next start is a new one")
        p.stoppedByHand(a); press(p, a)
        XCTAssertEqual(opened, 3, "the button always works")
    }

    func testAQuestionGoesAwayWithItsServer() {
        let p = launch()
        run(p, a); p.serverStopped(a)
        XCTAssertNil(p.question)
        XCTAssertEqual(p.state, .init(), "not counted as a refusal")
    }

    func testWaitsForAnotherWindow() {
        let p = launch()
        var tour = true
        p.busy = { tour }
        p.appOpened()
        XCTAssertNil(p.question)
        p.windowClosed()
        XCTAssertNil(p.question, "still open")
        tour = false
        p.windowClosed()
        XCTAssertNotNil(p.question)
        XCTAssertNil(p.question?.serverID, "asked for all servers")
        p.answer(.once)
        run(p, a); run(p, b)
        XCTAssertEqual(opened, 2)
        run(launch(), a)
        XCTAssertEqual(opened, 2, "not remembered after quitting")
    }

    func testPeopleWhoAlreadyChoseAreNotAsked() {
        defaults.set(true, forKey: "cp.autoTunnel")
        let on = launch()
        on.appOpened(); run(on, a)
        XCTAssertNil(on.question); XCTAssertEqual(opened, 1)
        defaults.set(false, forKey: "cp.autoTunnel")
        let off = launch()
        off.appOpened(); run(off, a)
        XCTAssertNil(off.question); XCTAssertEqual(opened, 1)
        press(off, a)
        XCTAssertNotNil(off.question, "the button still works, and asks")
    }

    func testAskMeAgain() {
        let p = launch()
        run(p, a); p.answer(.allow)
        XCTAssertTrue(p.hasAnswer)
        p.forget()
        XCTAssertFalse(p.hasAnswer)
        XCTAssertNil(defaults.object(forKey: "cp.autoTunnel"))
        run(p, b)
        XCTAssertNotNil(p.question)
    }
}
