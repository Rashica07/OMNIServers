import SwiftUI

/// just UI's switch, 54 × 34. Off: a white rounded square on grey. On: the track fills and the knob becomes a circle.
/// On is black and white, not crimson: crimson means "this button does something" and nothing else (docs/design.md).
private struct CPSwitch: View {
    let on: Bool
    var hovering = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        RoundedRectangle(cornerRadius: 17, style: .circular)
            .fill(on ? CPColor.ink : hovering ? CPColor.surface4 : CPColor.surface3)
            .overlay(RoundedRectangle(cornerRadius: 17, style: .circular).strokeBorder(on ? .clear : CPColor.lineStrong, lineWidth: 1))
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: on ? 13 : 9, style: .continuous)
                    .fill(on ? CPColor.solid : CPColor.inkDim)
                    .frame(width: 26, height: 26)
                    .offset(x: on ? 24 : 4)
            }
            .frame(width: 54, height: 34)
            .animation(still ? nil : CPMotion.hover, value: on)
            .animation(CPMotion.hover, value: hovering)
    }
}

/// The whole row is the switch, so there is no small target to hit. VoiceOver reads it out as a switch.
struct CPSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        let configuration: Configuration
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            Button { configuration.isOn.toggle() } label: {
                HStack(spacing: 14) {
                    configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                    CPSwitch(on: configuration.isOn, hovering: hovering && isEnabled)
                }
                .contentShape(Rectangle())
            }
            .cpPlain()
            .onHover { hovering = $0 }
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
        }
    }
}

extension ToggleStyle where Self == CPSwitchStyle {
    static var cp: CPSwitchStyle { CPSwitchStyle() }
}

/// An on/off setting: title, explanation, switch.
struct CPSwitchRow: View {
    let title: String
    var hint: String?
    var divider = true
    @Binding var isOn: Bool

    var body: some View {
        VStack(spacing: 0) {
            if divider { Rectangle().fill(CPColor.lineSoft).frame(height: 1).padding(.bottom, 12) }
            Toggle(isOn: $isOn) { CPRowText(title: title, hint: hint) }.toggleStyle(.cp)
        }
    }
}

/// A box to tick, for agreeing to something or an extra beside another control. Settings use the switch.
struct CPCheckStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Box(configuration: configuration) }

    private struct Box: View {
        let configuration: Configuration
        @State private var hovering = false
        @Environment(\.labelsVisibility) private var labels

        var body: some View {
            // The text may hold a link, so it is a click area beside the button and not a part of it.
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Button { configuration.isOn.toggle() } label: {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(configuration.isOn ? CPColor.ink : hovering ? CPColor.surface4 : CPColor.surface3)
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(configuration.isOn ? .clear : CPColor.lineStrong, lineWidth: 1))
                        .overlay { if configuration.isOn { Image(icon: "check").font(.system(size: 13, weight: .bold)).foregroundStyle(CPColor.solid) } }
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .cpPlain(radius: 6)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                if labels != .hidden {
                    configuration.label.contentShape(Rectangle()).onTapGesture { configuration.isOn.toggle() }
                }
            }
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.checkbox) }
            .onHover { hovering = $0 }
            .animation(CPMotion.press, value: configuration.isOn)
        }
    }
}

extension ToggleStyle where Self == CPCheckStyle {
    static var cpCheck: CPCheckStyle { CPCheckStyle() }
}
