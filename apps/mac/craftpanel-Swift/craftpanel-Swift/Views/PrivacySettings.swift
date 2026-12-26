import SwiftUI
import SwiftData

/// Settings, Privacy: every question OMNIServers asks, what was answered, and the way back. The same cards and words as
/// the Windows/Linux app's.
struct PrivacySettings: View {
    @Query private var servers: [ServerRecord]
    @State private var updates = AppDefaults.autoCheckUpdates

    var body: some View {
        InternetSettings()
        SettingsCard(title: "Downloading and running servers", symbol: "download",
                     description: "OMNIServers downloads server files, and Java if it is missing, and runs them on this computer.") {
            Text(CreatePermission.status(allowed: CreatePermission.shared.allowed, hasServers: !servers.isEmpty))
                .font(CPFont.body()).foregroundStyle(CPColor.ink)
        }
        SettingsCard(title: "Minecraft's EULA", symbol: "file",
                     description: "The licence of Mojang, who make Minecraft.") {
            Text("Never remembered. You are asked for every new server.").font(CPFont.body()).foregroundStyle(CPColor.ink)
        }
        SettingsCard(title: "Updates", symbol: "refresh") {
            CPSwitchRow(title: "Look for updates automatically", hint: "Asks GitHub for the newest version when OMNIServers opens.", divider: false, isOn: $updates)
                .onChange(of: updates) { _, v in AppDefaults.autoCheckUpdates = v }
        }
    }
}
