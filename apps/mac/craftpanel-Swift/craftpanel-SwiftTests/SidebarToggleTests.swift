import SwiftUI
import Testing
@testable import craftpanel_Swift

/// The button that shrinks the sidebar is drawn once, at one place, whichever width the sidebar has.
/// (This file held the test for moving the window buttons by hand, which the app no longer does.)
@MainActor
struct SidebarToggleTests {
    @Test func theToggleIsCentredInTheNarrowSidebarAndFitsTheWideOne() {
        #expect(CPSidebar.toggleLeading * 2 + CPSidebar.toggle == CPSidebar.rail)
        #expect(CPSidebar.toggleLeading >= CPSidebar.side)
        #expect(CPSidebar.toggleLeading + CPSidebar.toggle < CPSidebar.wide)
    }
}
