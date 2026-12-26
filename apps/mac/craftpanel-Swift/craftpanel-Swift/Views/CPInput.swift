import SwiftUI

extension EnvironmentValues {
    /// Set by `CPField` when it shows an error, so the box itself turns red too.
    @Entry var cpInvalid = false
}

// MARK: - The box

/// just UI's Input: a dark well with a thin line that brightens while you type.
struct CPFieldBox: ViewModifier {
    var focused = false
    var radius: CGFloat = CPControl.fieldRadius
    @Environment(\.cpInvalid) private var invalid
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(CPColor.field, in: shape)
            .overlay(shape.strokeBorder(invalid ? CPColor.bad : focused || (hovering && isEnabled) ? CPColor.lineStrong : CPColor.line, lineWidth: 1))
            .overlay { if focused { shape.inset(by: -1).strokeBorder(invalid ? CPColor.bad : CPColor.lineStrong, lineWidth: 1) } }
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { hovering = $0 }
            .animation(CPMotion.press, value: hovering)
            .animation(CPMotion.press, value: focused)
    }
}

/// `.textFieldStyle(.cp)` for text and password fields. 40 pt high, 32 with `.controlSize(.small)`.
struct CPTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View { CPTextFieldBody(field: configuration) }
}

private struct CPTextFieldBody<F: View>: View {
    let field: F
    @FocusState private var focused: Bool
    @Environment(\.controlSize) private var size

    var body: some View {
        field
            .textFieldStyle(.plain)
            .focused($focused)
            .foregroundStyle(CPColor.ink)
            .padding(.horizontal, size == .small ? 10 : 14).padding(.vertical, size == .small ? 6 : 10)
            .frame(minHeight: size == .small ? CPControl.small : CPControl.height)   // a many-line field may grow
            .modifier(CPFieldBox(focused: focused, radius: size == .small ? 10 : CPControl.fieldRadius))
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
    }
}

extension TextField where Label == Text {
    /// A field with example text in it, in just UI's strength for that (60%). macOS has its own, and an empty field looked filled in.
    init(cp example: String, text: Binding<String>, axis: Axis = .horizontal) {
        self.init(text: text, prompt: Text(example).foregroundStyle(CPColor.palette.placeholder.color), axis: axis) { Text(example) }
    }
}

extension SecureField where Label == Text {
    init(cp example: String, text: Binding<String>) {
        self.init(text: text, prompt: Text(example).foregroundStyle(CPColor.palette.placeholder.color)) { Text(example) }
    }
}

extension TextFieldStyle where Self == CPTextFieldStyle {
    static var cp: CPTextFieldStyle { CPTextFieldStyle() }
}

/// The same box round a many-line `TextEditor`.
struct CPEditor: View {
    @Binding var text: String
    var font: Font = CPFont.mono()
    var minHeight: CGFloat = 80
    let label: String
    @FocusState private var focused: Bool

    var body: some View {
        TextEditor(text: $text)
            .font(font)
            .foregroundStyle(CPColor.ink)
            .scrollContentBackground(.hidden)
            .focused($focused)
            .padding(.horizontal, 9).padding(.vertical, 10)
            .frame(minHeight: minHeight)
            .modifier(CPFieldBox(focused: focused))
            .accessibilityLabel(label)
    }
}

/// "Label ........ value" across the whole width, for facts in a card.
struct CPFactStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 14) {
            configuration.label.font(CPFont.text(13)).foregroundStyle(CPColor.inkDim).layoutPriority(1)
            Spacer(minLength: 8)
            configuration.content.foregroundStyle(CPColor.ink)
        }
        .frame(minHeight: 24)
    }
}

// MARK: - Search

/// just UI's SearchBar: icon, text, and a cross that clears it.
struct CPSearchField: View {
    let prompt: String
    @Binding var text: String
    var small = false
    /// Called for Esc when the field is already empty.
    var onEscape: (() -> Void)?
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: small ? 8 : 12) {
            Image(icon: "search").font(.system(size: small ? 14 : 16)).foregroundStyle(CPColor.inkFaint)
            TextField(cp: prompt, text: $text)
                .textFieldStyle(.plain)
                .font(CPFont.text(small ? 13 : 14))
                .foregroundStyle(CPColor.ink)
                .focused($focused)
                .onSubmit(onSubmit)
                .onKeyPress(.escape) {
                    if !text.isEmpty { text = "" } else if let onEscape { onEscape() } else { return .ignored }
                    return .handled
                }
            if !text.isEmpty { IconButton(icon: "x", size: 22, help: "Clear the search") { text = ""; focused = true } }
        }
        .padding(.leading, small ? 12 : 16).padding(.trailing, small ? 6 : 10)
        .frame(height: small ? CPControl.small : CPControl.height)
        .modifier(CPFieldBox(focused: focused, radius: small ? 12 : 16))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

// MARK: - Number

/// Minus, the number, plus. just UI has no such control, so it is made of its field and its icon buttons.
struct CPStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step = 1
    /// What the number is, for VoiceOver.
    let label: String
    var unit = ""
    /// As high as a normal field, to stand beside one.
    var tall = false
    @State private var typed = ""
    @FocusState private var focused: Bool

    private var words: String { unit.isEmpty ? "\(value)" : "\(value) \(unit)" }

    var body: some View {
        HStack(spacing: 2) {
            button("minus", "Less", enabled: value > range.lowerBound) { set(value - step) }
            TextField("", text: $typed)
                .textFieldStyle(.plain)
                .font(CPFont.text(13, weight: .medium)).monospacedDigit()
                .foregroundStyle(CPColor.ink)
                .multilineTextAlignment(.center)
                .frame(width: max(34, CGFloat(String(range.upperBound).count) * 9 + 10))
                .focused($focused)
                .onSubmit(commit)
                .onKeyPress(.upArrow) { set(value + step); return .handled }
                .onKeyPress(.downArrow) { set(value - step); return .handled }
                .accessibilityLabel(label)
            if !unit.isEmpty { Text(unit).font(CPFont.text(12)).foregroundStyle(CPColor.inkFaint).accessibilityHidden(true) }
            button("plus", "More", enabled: value < range.upperBound) { set(value + step) }
        }
        .padding(.horizontal, tall ? 7 : 3)
        .frame(height: tall ? CPControl.height : CPControl.small)
        .modifier(CPFieldBox(focused: focused, radius: tall ? CPControl.fieldRadius : 10))
        .fixedSize()
        .onAppear { typed = "\(value)" }
        .onChange(of: value) { _, v in typed = "\(v)" }
        .onChange(of: focused) { _, f in if !f { commit() } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(label): \(words)")
    }

    private func button(_ icon: String, _ help: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        IconButton(icon: icon, size: 26, tint: CPColor.inkDim, help: "\(help): \(label)", action: action)
            .buttonRepeatBehavior(.enabled).disabled(!enabled)
    }

    private func set(_ v: Int) { value = min(max(v, range.lowerBound), range.upperBound); typed = "\(value)" }
    private func commit() { if let v = Int(typed.trimmingCharacters(in: .whitespaces)) { set(v) } else { typed = "\(value)" } }
}
