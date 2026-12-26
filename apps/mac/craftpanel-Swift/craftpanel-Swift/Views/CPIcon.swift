import Foundation
import SwiftUI

// The app's icons are Lucide, the same set the Windows and Linux app draws. The names are the folders in
// `Assets.xcassets/Lucide`. To add one, see `scripts/gen_icons.swift`.

extension Image {
    /// A Lucide icon. It is a symbol: size it with `.font`, colour it with `.foregroundStyle`.
    init(icon name: String) {
        // Without a label VoiceOver would read out the asset name, "Lucide/trash".
        self.init("Lucide/\(name)", label: Text(verbatim: name.replacingOccurrences(of: "-", with: " ")))
    }
}

extension Label where Title == Text, Icon == Image {
    /// A title with a Lucide icon in front.
    init(_ titleKey: LocalizedStringKey, icon name: String) {
        self.init { Text(titleKey) } icon: { Image(icon: name) }
    }

    /// A title with a Lucide icon in front.
    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, icon name: String) {
        self.init { Text(title) } icon: { Image(icon: name) }
    }
}

extension Button where Label == SwiftUI.Label<Text, Image> {
    /// A button with a title and a Lucide icon.
    init(_ titleKey: LocalizedStringKey, icon name: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUI.Label(titleKey, icon: name) }
    }

    /// A button with a title and a Lucide icon.
    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, icon name: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUI.Label(title, icon: name) }
    }

    /// A button with a role (such as `.destructive`), a title and a Lucide icon.
    init(_ titleKey: LocalizedStringKey, icon name: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(titleKey, icon: name) }
    }

    /// A button with a role (such as `.destructive`), a title and a Lucide icon.
    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, icon name: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(title, icon: name) }
    }
}

extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    /// An empty state with a Lucide icon.
    init(_ titleKey: LocalizedStringKey, icon name: String, description: Text? = nil) {
        self.init { SwiftUI.Label(titleKey, icon: name) } description: { description }
    }

    /// An empty state with a Lucide icon.
    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, icon name: String, description: Text? = nil) {
        self.init { SwiftUI.Label(title, icon: name) } description: { description }
    }
}
