import SwiftUI

/// A time of day as "HH:MM", typed into a field like any other. What can't be read as a time goes back to what was
/// there.
struct CPTimeField: View {
    let label: String
    @Binding var time: String

    @State private var typed = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(cp: label, text: $typed)
            .textFieldStyle(.cp)
            .font(CPFont.mono(13))
            .frame(width: 90)
            .focused($focused)
            .accessibilityLabel(label)
            .onAppear { typed = time }
            .onChange(of: time) { _, v in if !focused { typed = v } }
            // Kept as soon as it reads as a whole time, so "Save" pressed with the field still active has it.
            .onChange(of: typed) { _, v in if v.count >= 4, let t = Self.read(v), v.contains(":") || v.count == 4 { time = t } }
            .onChange(of: focused) { _, on in if !on { finish() } }
            .onSubmit { finish() }
    }

    private func finish() {
        if let t = Self.read(typed) { time = t }
        typed = time
    }

    /// "9", "9:5", "09:05" and "0905" as "HH:MM"; nil when it is no time of day.
    nonisolated static func read(_ text: String) -> String? {
        let s = text.trimmingCharacters(in: .whitespaces)
        var parts = s.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        if parts.count == 1 {
            parts = s.count <= 2 ? [s, "0"] : [String(s.dropLast(2)), String(s.suffix(2))]
        }
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty && $0.count <= 2 && $0.allSatisfy(\.isNumber) }),
              let h = Int(parts[0]), let m = Int(parts[1]), h < 24, m < 60 else { return nil }
        return String(format: "%02d:%02d", h, m)
    }
}
