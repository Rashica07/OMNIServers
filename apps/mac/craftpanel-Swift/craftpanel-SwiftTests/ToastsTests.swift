import XCTest
@testable import craftpanel_Swift

/// One notice at a time. The Windows/Linux app has the same rules, tested in `ToastTests.cs`.
@MainActor
final class ToastsTests: XCTestCase {
    func testCopyPutsTextOnClipboardAndToasts() {
        let t = Toasts()
        t.copy("play.example.com", what: "Address")
        XCTAssertEqual(NSPasteboard.general.string(forType: .string), "play.example.com")
        XCTAssertEqual(t.current?.title, "Address copied")
    }

    func testANewOneTakesThePlaceOfTheOld() {
        let t = Toasts()
        t.show("Saved"); t.show("Started")
        XCTAssertEqual(t.current?.title, "Started")
        XCTAssertNil(t.next)
        t.dismiss(t.current!.id)
        XCTAssertNil(t.current)
    }

    func testAnErrorIsNotCoveredBySmallNews() {
        let t = Toasts()
        t.error("Couldn't start", detail: "port busy")
        t.show("Copied"); t.show("Steve joined", serverID: UUID())
        XCTAssertEqual(t.current?.title, "Couldn't start")
        XCTAssertEqual(t.next?.title, "Steve joined", "only the newest waits")
        t.dismiss(t.current!.id)
        XCTAssertEqual(t.current?.title, "Steve joined")
    }

    func testANewErrorReplacesAnOldOne() {
        let t = Toasts()
        t.error("First"); t.show("Copied"); t.error("Second")
        XCTAssertEqual(t.current?.title, "Second")
        XCTAssertNil(t.next)
        XCTAssertGreaterThan(t.current!.seconds, 5)
    }

    func testDismissingAnOldOneChangesNothing() {
        let t = Toasts()
        t.show("Old"); let old = t.current!.id
        t.show("New"); t.dismiss(old)
        XCTAssertEqual(t.current?.title, "New")
    }
}
