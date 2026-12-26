import SwiftUI

/// What stands behind the PIN. Every window that shows settings or servers goes through here, so none can be forgotten.
struct LockGate<Content: View>: View {
    let unlocked: Bool
    let onUnlock: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        if unlocked { content() } else { LockScreenView(onUnlock: onUnlock) }
    }
}

/// The PIN gate shown at launch when `AppLock.shared.isSet` — direct
/// counterpart of the Tauri app's lock screen (`App.tsx`'s `locked`
/// state). Offers Touch ID first when available, PIN always as the
/// fallback — the native win the plan calls out for this feature.
struct LockScreenView: View {
    let onUnlock: () -> Void

    @State private var pin = ""
    @State private var errorText: String?
    @State private var triedBiometrics = false

    var body: some View {
        VStack(spacing: 18) {
            LogoMark(size: 64)
            VStack(spacing: 4) {
                Text("OMNIServers is locked")
                    .font(CPFont.section())
                    .foregroundStyle(CPColor.ink)
                Text("Enter your PIN to continue.")
                    .font(CPFont.caption())
                    .foregroundStyle(CPColor.inkFaint)
            }

            VStack(spacing: 8) {
                SecureField(cp: "PIN", text: $pin)
                    .textFieldStyle(.cp)
                    .onSubmit(tryUnlock)
                if let errorText {
                    Text(errorText).font(CPFont.tiny()).foregroundStyle(CPColor.bad)
                }
                Button { tryUnlock() } label: { Text("Unlock").frame(maxWidth: .infinity) }
                    .cpButton(.primary)
                    .disabled(pin.isEmpty)

                if BiometricUnlock.isAvailable {
                    Button {
                        Task { await tryBiometrics() }
                    } label: {
                        Label("Unlock with Touch ID", icon: "fingerprint-pattern")
                    }
                    .cpPlain()
                    .foregroundStyle(CPColor.accentSoft)
                    .padding(.top, 4)
                }
            }
        }
        .frame(width: 240)
        .padding(.horizontal, 48).padding(.vertical, 40)
        .background(CPColor.overlay, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(CPColor.line))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            guard !triedBiometrics else { return }
            triedBiometrics = true
            await tryBiometrics()
        }
    }

    private func tryUnlock() {
        let entered = pin
        Task {
            // Argon2id is deliberately slow; never on the main thread.
            let ok = await Task.detached { AppLock.shared.check(pin: entered) }.value
            if ok { onUnlock() } else { errorText = "Wrong PIN."; pin = "" }
        }
    }

    private func tryBiometrics() async {
        guard !isRunningUnitTests, await BiometricUnlock.authenticate(reason: "unlock OMNIServers") else { return }
        onUnlock()
    }
}
