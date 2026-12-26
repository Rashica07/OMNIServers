import SwiftUI

/// The frame of every page of a server and of the app's settings, the same as the Windows/Linux app's: one column in the
/// middle, never wider than it reads well, with the same room around it and between its cards.
enum CPPageFrame {
    static let width: CGFloat = 760
    /// Pages with a chart may use more.
    static let wide: CGFloat = 900
    static let sides: CGFloat = 24, ends: CGFloat = 20, gap: CGFloat = 16
}

struct CPPage<Content: View>: View {
    var width = CPPageFrame.width
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CPPageFrame.gap) { content() }
                .frame(maxWidth: width, alignment: .leading)
                .padding(.horizontal, CPPageFrame.sides)
                .padding(.vertical, CPPageFrame.ends)
                .frame(maxWidth: .infinity)
        }
    }
}
