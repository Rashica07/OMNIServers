import SwiftUI

/// Icon + title + description header wrapping a body — the SwiftUI
/// counterpart of the Tauri app's own `Card` component (`ui.tsx`), used
/// so every settings surface actually matches its visual language
/// instead of falling back to a flat `Form` `Section` with no icon or
/// description. `ScrollView` + `LazyVStack` of these replaces `Form`
/// entirely on this screen — `Form`'s own `Section` styling has no room
/// for a card header at all.
struct SettingsCard<Content: View>: View {
    let title: String
    let symbol: String
    var description: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                Image(icon: symbol)
                    .font(.system(size: 18))
                    .foregroundStyle(CPColor.inkDim)
                    .frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(CPFont.display(16, weight: .bold))
                        .foregroundStyle(CPColor.ink)
                    if let description {
                        Text(description)
                            .font(CPFont.text(12))
                            .foregroundStyle(CPColor.inkFaint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 4)

            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 18)
        }
        .background(CPColor.surface2)
        .clipShape(RoundedRectangle(cornerRadius: CPRadius.xl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CPRadius.xl, style: .continuous)
                .strokeBorder(CPColor.lineSoft, lineWidth: 1)
        )
    }
}

/// An on/off setting in a card, with room under it for the details that only matter while it is on.
struct CardToggleRow<Trailing: View>: View {
    let label: String
    @Binding var isOn: Bool
    var note: String?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $isOn) { CPRowText(title: label, hint: note) }.toggleStyle(.cp)
            if isOn { trailing().font(CPFont.text(12)).foregroundStyle(CPColor.inkDim) }
        }
    }
}

extension CardToggleRow where Trailing == EmptyView {
    init(label: String, isOn: Binding<Bool>, note: String? = nil) {
        self.init(label: label, isOn: isOn, note: note) { EmptyView() }
    }
}
