import SwiftUI

/// The words of the four windows that hang from the main one, the same as the Windows/Linux app's.
enum WindowWords {
    static let addTitle = "Add a server", addLine = "From a folder you already have.", addVerb = "Add server"
    static let changeTitle = "Change version or loader"
    static let changeLine = "Only the server jar is replaced. Your world, mods, plugins and settings stay. A backup is taken first."
    static let changeVerb = "Change version"
    static let duplicateTitle = "Duplicate server", duplicateVerb = "Duplicate"
    static func duplicateLine(_ name: String) -> String { "A new, independent copy of “\(name)”: its world, plugins or mods, and settings. The original is not changed." }
    static let moveTitle = "Move to OMNIHost", moveVerb = "Move to OMNIHost"
    static func moveLine(_ name: String) -> String { "“\(name)” is copied into a new OMNIHost server. This one is not changed." }
}

/// One window: a title and one line, what it is about, what went wrong, then Cancel and the verb side by side.
struct CPWindow<Content: View>: View {
    static var width: CGFloat { 520 }

    let title: String
    let line: String
    var error: String?
    /// The main button. nil: there is nothing to do here but close.
    var verb: String?
    var busy = false
    var ready = true
    var action: () -> Void = {}
    @ViewBuilder var content: () -> Content

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(CPFont.section()).foregroundStyle(CPColor.ink).accessibilityAddTraits(.isHeader)
                    Text(line).font(CPFont.body()).foregroundStyle(CPColor.inkDim).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button { dismiss() } label: {
                    Image(icon: "x").font(CPIcon.small(.semibold)).foregroundStyle(CPColor.inkDim)
                        .frame(width: 32, height: 32).background(CPColor.surface3, in: Circle())
                }
                .cpTap(radius: 16).iconHelp("Close").disabled(busy)
            }
            .padding(.bottom, CPPageFrame.gap)

            // As tall as what is in it, and scrolls when that is more than a window should be.
            ViewThatFits(in: .vertical) {
                column
                ScrollView { column }
            }
            .frame(maxHeight: 460)

            VStack(alignment: .leading, spacing: 12) {
                if let error { CPBanner(tone: .bad, message: error) }
                HStack(spacing: 10) {
                    Button(verb == nil ? "Close" : "Cancel") { dismiss() }
                        .cpButton(.secondary, block: true).disabled(busy).keyboardShortcut(.cancelAction)
                    if let verb {
                        Button(verb, action: action)
                            .cpButton(.primary, block: true, busy: busy).disabled(!ready)
                            .keyboardShortcut(.defaultAction)
                    }
                }
            }
            .padding(.top, CPPageFrame.gap)
        }
        .padding(24)
        .frame(width: Self.width)
        .background(CPColor.solid)
        .interactiveDismissDisabled(busy)
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: 12) { content() }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
