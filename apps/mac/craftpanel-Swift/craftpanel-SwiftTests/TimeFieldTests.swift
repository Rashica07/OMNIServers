import XCTest
@testable import craftpanel_Swift

final class TimeFieldTests: XCTestCase {
    func testReadsTheWaysAPersonTypesATime() {
        for (typed, time) in [("9", "09:00"), ("9:5", "09:05"), ("09:05", "09:05"), ("0905", "09:05"), ("930", "09:30"), (" 23:59 ", "23:59"), ("0", "00:00")] {
            XCTAssertEqual(CPTimeField.read(typed), time, typed)
        }
    }

    func testRefusesWhatIsNoTimeOfDay() {
        for typed in ["", "24:00", "12:60", "noon", "1:2:3", ":30", "12:", "-1", "12345"] {
            XCTAssertNil(CPTimeField.read(typed), typed)
        }
    }
}
