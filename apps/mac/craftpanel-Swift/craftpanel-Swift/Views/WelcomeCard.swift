import SwiftUI

/// The Overview without servers: three steps, the EULA and one button that does them.
struct WelcomeCard: View {
    let existing: [ServerRecord]
    let onCreated: (ServerRecord) -> Void
    @Bindable private var router = AppRouter.shared
    @State private var quick: QuickCreate

    init(existing: [ServerRecord], quick: QuickCreate? = nil, onCreated: @escaping (ServerRecord) -> Void) {
        self.existing = existing; self.onCreated = onCreated; _quick = State(initialValue: quick ?? QuickCreate())
    }

    /// For pictures: the card while it works, or after it failed.
    init(message: String? = nil, error: String? = nil) {
        self.init(existing: [], quick: QuickCreate(message: message, error: error)) { _ in }
    }

    var body: some View {
        let busy = quick.busy
        let shape = RoundedRectangle(cornerRadius: 24, style: .circular)
        VStack(spacing: 20) {
            LogoMark(size: 64)
            VStack(spacing: 6) {
                Text("Host your own Minecraft world").font(CPFont.display(24)).tracking(-0.48).foregroundStyle(CPColor.ink).accessibilityAddTraits(.isHeader)
                Text("OMNIServers runs it on this computer. Friends join with one address.").font(CPFont.text(13)).foregroundStyle(CPColor.inkDim)
            }
            .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 12) {
                step("plus", "Create", "The latest Minecraft, with the right memory.")
                step("play", "Start", "Java is installed for you if it is missing.")
                step("users", "Share", "The Network tab shows what friends should type.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let error = quick.error { CPBanner(tone: .bad, title: "Couldn't create the server", message: error) }
            if quick.refused { CPBanner(tone: .warn, title: "Nothing was created", message: CreatePermission.refused) }
            if !busy { EulaRow(accepted: $quick.eula) }
            VStack(spacing: 8) {
                Button(busy ? "Creating…" : "Create my server") { Task { await quick.press() } }.cpButton(.primary, block: true, busy: busy)
                    .disabled(!quick.eula && !busy).help(quick.eula || busy ? "" : "Accept the EULA first")
                if busy {
                    Text(quick.message).font(CPFont.text(12)).foregroundStyle(CPColor.inkDim).multilineTextAlignment(.center).frame(minHeight: CPControl.height)
                } else {
                    Button("Choose a version, modpack or game mode") { router.creating = .own }.cpButton(block: true)
                }
            }
            Button { Task { await UpdateFlow.shared.openLauncher() } } label: {
                Label("Play Minecraft with OMNI Launcher", icon: "cube").font(CPFont.text(12, weight: .medium)).padding(4)
            }
            .cpPlain().foregroundStyle(CPColor.inkDim).disabled(busy)
        }
        .padding(32)
        .frame(maxWidth: 480)
        .background(CPColor.surface2, in: shape)
        .overlay(shape.strokeBorder(CPColor.line, lineWidth: 1))
        .sheet(isPresented: $quick.asking) { DownloadQuestionView(java: true) { yes in Task { await quick.answer(yes) } } }
        .onAppear { quick.existing = existing; quick.done = onCreated }
    }

    private func step(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(icon: symbol).font(.system(size: 16)).foregroundStyle(CPColor.ink)
                .frame(width: 36, height: 36).background(CPColor.surface3, in: RoundedRectangle(cornerRadius: 14, style: .circular))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(CPFont.text(14, weight: .semibold)).foregroundStyle(CPColor.ink)
                Text(text).font(CPFont.text(12)).foregroundStyle(CPColor.inkDim).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
