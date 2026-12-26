import SwiftUI
import AppKit

/// "How do my friends join?" — the recommended join address (live tunnel
/// > saved manual address > LAN), a QR code, a reach ladder, and the
/// in-app `bore` tunnel. Direct UI port of `NetworkPanel.tsx`'s core
/// flow, backed by `NetworkInfo`/`TunnelManager`/`QRCode`.
///
/// Automatic router port-forwarding (UPnP) and the Geyser UDP forward are
/// ported via the native `UPnP` client.
struct NetworkView: View {
    let server: ServerRecord
    @Environment(ProcessManager.self) private var processes

    @State private var info: NetInfo?
    @State private var ask: CPAsk?
    @State private var grant: PageGrant?
    @State private var loading = true
    @State private var manualAddress = ""
    @State private var tunnelBusy = false
    @State private var tunnelErrorShown: String?
    @State private var xp: CrossplayStatus?
    private enum CrossplayWork { case install, update }
    @State private var xpWork: CrossplayWork?
    @State private var xpErrorText: String?
    @State private var bedrockPublicIP: String?
    @State private var upnp: (available: Bool, mapped: Bool)?
    private enum ForwardWork { case open, close }
    @State private var upnpWork: ForwardWork?
    @State private var upnpAddress: String?
    @State private var upnpError: String?
    @State private var inviteCopied = false
    @State private var lanTestBusy = false
    @State private var lanTestResult: String?

    private var root: URL { URL(fileURLWithPath: server.path) }
    private var tunnelStatus: TunnelStatus { TunnelManager.shared.status(server.id) }

    /// Saved manual address > live tunnel > LAN (same as the header chip). Matches `net_info`'s own
    /// precedence exactly, minus the UPnP-mapped-public-address rung this
    /// build doesn't compute (see the type's doc comment).
    private var recommended: String? {
        let saved = server.manualTunnelAddress?.trimmingCharacters(in: .whitespaces) ?? ""
        if !saved.isEmpty { return saved }
        if let live = tunnelStatus.address { return live }
        if upnp?.mapped == true, let pub = info?.publicAddress { return pub }
        return info?.lanAddress
    }

    private var viaTunnel: Bool { tunnelStatus.address != nil && !hasManual }
    private var hasManual: Bool { !(server.manualTunnelAddress?.trimmingCharacters(in: .whitespaces).isEmpty ?? true) }
    private var viaManual: Bool {
        hasManual
    }
    private var lanOnly: Bool { !viaTunnel && !viaManual }

    var body: some View {
        CPPage {
            if loading {
                ProgressView("Working out how friends can reach you…")
                    .frame(maxWidth: .infinity)
                    .padding(40)
            } else {
                joinCard
                outsideWifiCard
                PlayitCard(server: server)
                ShareCard(server: server)
                PortRulesCard(server: server)
                reachLadderCard
                upnpCard
                tunnelCard
                manualAddressCard
                if let xp, xp.compatible {
                    crossplayCard(xp)
                }
            }
        }
        .navigationTitle("Network")
        .cpAsk($ask)
        .cpGrant($grant)
        .task(id: server.id) {
            manualAddress = server.manualTunnelAddress ?? ""
            await reload()
        }
    }

    // MARK: - Bedrock cross-play

    private func crossplayCard(_ status: CrossplayStatus) -> some View {
        SettingsCard(title: "Bedrock cross-play", symbol: "gamepad",
                     description: "Let friends on phone, console or the Windows store edition join this Java server — no Java account needed.") {
            if let xpErrorText {
                Label(xpErrorText, icon: "alert")
                    .font(CPFont.tiny()).foregroundStyle(CPColor.warn)
            }
            if !status.geyser {
                Button(xpWork == .install ? "Installing…" : "Turn on cross-play") {
                    Task { await enableCrossplay() }
                }
                .cpButton(.primary, busy: xpWork == .install).disabled(xpWork != nil)
            } else {
                HStack(spacing: 6) {
                    Label("Geyser", icon: "check").font(CPFont.tiny()).foregroundStyle(CPColor.ok)
                    Label(status.floodgate ? "Floodgate" : "Floodgate missing", icon: status.floodgate ? "check" : "alert")
                        .font(CPFont.tiny()).foregroundStyle(status.floodgate ? CPColor.ok : CPColor.warn)
                }
                if status.needsUpdate {
                    Label("This Geyser is too old for Bedrock 26.60 (needs build \(BedrockNetwork.minGeyserBuild) or newer). Update it so players on the new Bedrock version can join.",
                          icon: "alert")
                        .font(CPFont.tiny()).foregroundStyle(CPColor.warn)
                    Button(xpWork == .update ? "Updating…" : "Update Geyser") { Task { await updateGeyser() } }
                        .cpButton(.primary, size: .sm, busy: xpWork == .update).disabled(xpWork != nil)
                }
                if status.cloneRemotePort {
                    Label("Geyser's config has clone-remote-port on, which can't use the built-in Bedrock sign-in. Turn it off in Geyser's config.yml.",
                          icon: "alert")
                        .font(CPFont.tiny()).foregroundStyle(CPColor.warn)
                }
                let bedrockAddr = BedrockNetwork.bedrockAddress(publicIP: bedrockPublicIP, lanIP: info?.lanAddress, port: Int(status.bedrockPort))
                if !bedrockAddr.isEmpty {
                    Text("\(bedrockPublicIP == nil ? "Bedrock address on your Wi-Fi" : "Bedrock address"): \(bedrockAddr)")
                        .font(CPFont.mono(11))
                        .textSelection(.enabled)
                }
                Text("Bedrock 26.60 signs in over TCP and plays over UDP on port \(status.bedrockPort), so both must be open. \(BedrockNetwork.tunnelNote) \(BedrockNetwork.trustPromptNote)")
                    .font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
                Button("Forward TCP + UDP \(status.bedrockPort) automatically") {
                    let port = Int(status.bedrockPort)
                    grant = PagePermission.shared.request(.routerPort(port)) { Task { await forwardBedrock(port) } }
                }
                .cpButton(.secondary, size: .sm)
                Button("Remove Cross-play", role: .destructive) {
                    ask = CPAsk(question: .removeCrossplay) {
                        CrossplayManager.disable(serverDir: root, serverType: server.serverType)
                        xp = CrossplayManager.status(serverDir: root, serverType: server.serverType)
                    }
                }
                .cpButton(.danger, size: .sm)
                .disabled(xpWork != nil)
            }
        }
    }

    private func updateGeyser() async {
        xpWork = .update; xpErrorText = nil
        defer { xpWork = nil }
        do {
            xp = try await CrossplayManager.updateGeyser(serverDir: root, serverType: server.serverType)
        } catch {
            xpErrorText = error.localizedDescription
            xp = CrossplayManager.status(serverDir: root, serverType: server.serverType)
        }
    }

    private func enableCrossplay() async {
        xpWork = .install; xpErrorText = nil
        defer { xpWork = nil }
        do {
            xp = try await CrossplayManager.enable(serverDir: root, serverType: server.serverType, mcVersion: server.mcVersion)
        } catch {
            xpErrorText = error.localizedDescription
            xp = CrossplayManager.status(serverDir: root, serverType: server.serverType)
        }
    }

    // MARK: - Join address + QR

    private var joinCard: some View {
        SettingsCard(title: "Tell your friends to join", symbol: "signal") {
            if let recommended {
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(recommended)
                                .font(CPFont.mono(13).weight(.semibold))
                                .foregroundStyle(CPColor.accentSoft)
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .textSelection(.enabled)
                            IconButton(icon: "copy", size: 26, help: "Copy") {
                                copy(recommended)
                            }
                        }
                        reachBanner
                    }
                    Spacer(minLength: 0)
                    if let img = QRCode.image(for: recommended) {
                        VStack(spacing: 4) {
                            Image(nsImage: img)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 108, height: 108)
                                .padding(8)
                                .background(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Label("Scan on a phone", icon: "smartphone")
                                .font(CPFont.tiny())
                                .foregroundStyle(CPColor.inkFaint)
                        }
                    }
                }
                HStack(spacing: 10) {
                    Button(inviteCopied ? "Invite copied" : "Copy invite") { copyInvite() }.cpButton(block: true)
                    Button(lanTestBusy ? "Checking…" : "Test this network") { Task { await testLAN() } }.cpButton(block: true, busy: lanTestBusy)
                }
                if lanOnly, !tunnelStatus.running {
                    Button(tunnelBusy ? "Starting…" : "Make it work from anywhere") { startTunnel() }
                        .cpButton(.primary, block: true, busy: tunnelBusy)
                        .disabled(TunnelPermission.shared.blocked(server.id))
                }
                if let lanTestResult {
                    Text(lanTestResult).font(CPFont.caption()).foregroundStyle(CPColor.inkDim).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("OMNIServers works out the join address from the running server's port. Start it once and this page fills in.")
                    .font(CPFont.caption())
                    .foregroundStyle(CPColor.inkFaint)
            }
        }
    }

    private var reachBanner: some View {
        let (icon, title, blurb, ok): (String, String, String, Bool) =
            viaTunnel
                ? ("globe", "Anyone, anywhere.", "Reachable through the tunnel.", true)
                : viaManual
                    ? ("globe", "Anyone, anywhere.", "Reachable at the address you set.", true)
                    : ("wifi", "Only people on your Wi-Fi.", "Friends somewhere else won't reach this yet — turn on the free tunnel below.", false)
        return Label {
            (Text(title).font(CPFont.tiny(.semibold)) + Text(" \(blurb)"))
        } icon: {
            Image(icon: icon)
        }
        .font(CPFont.tiny())
        .foregroundStyle(ok ? CPColor.okSoft : CPColor.warnSoft)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background((ok ? CPColor.ok : CPColor.warn).opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    // MARK: - Reach ladder

    /// Plain-language answer to "how do friends outside my Wi-Fi join?".
    private var outsideWifiCard: some View {
        SettingsCard(title: "Friends outside your Wi-Fi?", symbol: "globe",
                     description: isUDP
                        ? "Bedrock can't use the free tunnel. Forward TCP and UDP port \(info?.port ?? NetworkInfo.port(serverDir: root)) on your router to this Mac, then share your public IP."
                        : "Two steps: start the free tunnel below, then send friends the address it shows. No router settings needed.") {
            if !isUDP {
                HStack(spacing: 8) {
                    Label(tunnelStatus.running ? (tunnelStatus.address ?? "Opening the tunnel…") : "Tunnel is off",
                          icon: tunnelStatus.running ? "check-circle" : "circle-dashed")
                        .font(CPFont.caption()).foregroundStyle(tunnelStatus.running ? CPColor.ok : CPColor.inkFaint)
                    Spacer()
                    if !tunnelStatus.running {
                        Button(tunnelBusy ? "Starting…" : "Start tunnel") { startTunnel() }
                            .cpButton(.primary, size: .sm, busy: tunnelBusy).disabled(TunnelPermission.shared.blocked(server.id))
                    } else if let a = tunnelStatus.address {
                        Button("Copy address") { copy(a) }.cpButton(.secondary, size: .sm)
                    }
                }
            }
            Button("Step-by-step help") {
                AppRouter.shared.helpContext = "public"; AppRouter.shared.showHelp = true
            }
            .cpButton(.secondary, size: .sm)
        }
    }

    private var reachLadderCard: some View {
        SettingsCard(title: "Who can reach this server", symbol: "layers") {
            ReachRow(
                symbol: "wifi", label: "People on your Wi-Fi",
                detail: info?.lanAddress.map { "Anyone in the house can use \($0)" } ?? "Start the server to find your local address.",
                state: info?.lanAddress != nil ? .ok : .off
            )
            Rectangle().fill(CPColor.lineSoft).frame(height: 1)
            ReachRow(
                symbol: "globe", label: "People on the internet",
                detail: viaTunnel ? "Reachable through the tunnel."
                    : viaManual ? "Reachable at the address you set."
                    : (info?.likelyCGNAT ?? false) ? "Your internet provider blocks port-forwarding (carrier NAT). Use the tunnel."
                    : "Not reachable yet — start the tunnel below, or forward the port on your router.",
                state: (viaTunnel || viaManual) ? .ok : .warn
            )
            if lanOnly {
                Rectangle().fill(CPColor.lineSoft).frame(height: 1)
                VStack(alignment: .leading, spacing: 6) {
                    Text("School or guest Wi-Fi?").font(CPFont.caption(.medium))
                    Text("Those networks can stop devices from seeing each other, even when the server is running. Copy this exact request for IT, or use the tunnel above.")
                        .font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
                    Button("Copy request for IT") {
                        copy(NetworkInvite.schoolNetworkRequest(port: info?.port ?? NetworkInfo.port(serverDir: root), udp: isUDP, bothProtocols: isUDP))
                    }
                    .cpButton(.secondary, size: .sm)
                }
            }
        }
    }

    // MARK: - UPnP

    private var isUDP: Bool { server.serverType.isBedrock }

    /// Java: TCP. Bedrock 26.60: TCP sign-in plus UDP game on the same port.
    private func upnpRules(_ port: UInt16) -> [PortRule] {
        [PortRule(proto: isUDP ? .both : .tcp, port: Int(port), label: "Game")]
    }

    private var upnpCard: some View {
        SettingsCard(title: "Automatic port-forward", symbol: "router",
                     description: "Asks your router (UPnP) to forward this server's \(isUDP ? "TCP and UDP" : "TCP") port to this Mac for 24 hours. Works on most home routers; not on carrier-NAT connections.") {
            VStack(alignment: .leading, spacing: 8) {
                if upnp == nil {
                    Label("Looking for your router…", icon: "hourglass").font(CPFont.caption()).foregroundStyle(CPColor.inkFaint)
                } else if upnp?.available == false {
                    Text("No UPnP router found on this network — use the tunnel instead.").font(CPFont.caption()).foregroundStyle(CPColor.inkFaint)
                } else {
                    HStack {
                        if upnp?.mapped == true {
                            Badge(text: "Forwarded", tone: .ok, symbol: "check")
                            if let a = upnpAddress ?? info?.publicAddress {
                                Text(a).font(CPFont.mono(12)).textSelection(.enabled)
                            }
                            Spacer()
                            Button(upnpWork == .close ? "Removing…" : "Remove") { Task { await upnpRemove() } }.cpButton(.secondary, size: .sm, busy: upnpWork == .close).disabled(upnpWork != nil)
                        } else {
                            Button(upnpWork == .open ? "Forwarding…" : "Forward port \(info?.port ?? NetworkInfo.port(serverDir: root))") {
                                let port = Int(info?.port ?? NetworkInfo.port(serverDir: root))
                                grant = PagePermission.shared.request(.routerPort(port)) { Task { await upnpForward() } }
                            }
                            .cpButton(.primary, size: .sm, busy: upnpWork == .open).disabled(upnpWork != nil || (info?.likelyCGNAT ?? false))
                        }
                    }
                }
                if let upnpError { Text(upnpError).font(CPFont.tiny()).foregroundStyle(CPColor.bad) }
            }
        }
        .task(id: server.id) {
            let port = NetworkInfo.port(serverDir: root)
            upnp = await UPnP.status(rules: upnpRules(port))
            // Already open on the router: it was agreed to.
            if upnp?.mapped == true { PagePermission.shared.allow(.routerPort(Int(port))) }
        }
    }

    private func forwardBedrock(_ port: Int) async {
        do {
            let rules = BedrockNetwork.geyserRules(bedrockPort: port)
            let addr = try await UPnP.forward(rules: rules, description: "OMNIServers Bedrock (Geyser)")
            bedrockPublicIP = addr.split(separator: ":").first.map(String.init)
            xpErrorText = nil
        } catch { xpErrorText = error.localizedDescription }
    }

    private func upnpForward() async {
        upnpWork = .open; upnpError = nil
        defer { upnpWork = nil }
        do {
            upnpAddress = try await UPnP.forward(rules: upnpRules(info?.port ?? NetworkInfo.port(serverDir: root)))
            upnp = (true, true)
        } catch { upnpError = error.localizedDescription }
    }

    private func upnpRemove() async {
        upnpWork = .close; upnpError = nil
        defer { upnpWork = nil }
        do {
            try await UPnP.remove(rules: upnpRules(info?.port ?? NetworkInfo.port(serverDir: root)))
            upnp = (true, false); upnpAddress = nil
        } catch { upnpError = error.localizedDescription }
    }

    // MARK: - Tunnel

    private var tunnelCard: some View {
        SettingsCard(title: "Free tunnel", symbol: "link",
                     description: "One click gives you a bore.pub address reachable from anywhere. Stable while running; changes on restart.") {
            if tunnelStatus.running {
                if let addr = tunnelStatus.address {
                    Label(addr, icon: "check-circle")
                        .font(CPFont.mono(12))
                        .foregroundStyle(CPColor.ok)
                } else {
                    Label("Opening the tunnel…", icon: "hourglass")
                        .font(CPFont.caption()).foregroundStyle(CPColor.inkFaint)
                }
                Button("Stop Tunnel", role: .destructive) {
                    TunnelPermission.shared.stoppedByHand(server.id)
                }
            } else {
                Button(tunnelBusy ? "Starting…" : "Start Tunnel") {
                    startTunnel()
                }
                .cpButton(.primary, busy: tunnelBusy)
                .disabled(TunnelPermission.shared.blocked(server.id))
            }
            tunnelBlocked
            if let err = tunnelStatus.error { CPBanner(tone: .bad, message: err) }
        }
    }

    // MARK: - Manual address

    private var manualAddressCard: some View {
        SettingsCard(title: "Or paste your own address", symbol: "link",
                     description: "Already have a playit.gg / ngrok / static address? Paste it here — it wins over the LAN address whenever no tunnel is running.") {
            HStack {
                TextField(cp: "play.example.com:25565", text: $manualAddress)
                    .font(CPFont.mono(13))
                    .textFieldStyle(.cp)
                Button("Save") {
                    server.manualTunnelAddress = manualAddress.trimmingCharacters(in: .whitespaces)
                }
                .disabled(manualAddress.trimmingCharacters(in: .whitespaces) == (server.manualTunnelAddress ?? ""))
                if !(server.manualTunnelAddress ?? "").isEmpty {
                    Button("Clear", role: .destructive) {
                        manualAddress = ""
                        server.manualTunnelAddress = nil
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func reload() async {
        loading = true
        defer { loading = false }
        info = await NetworkInfo.info(serverDir: root)
        xp = CrossplayManager.status(serverDir: root, serverType: server.serverType)
    }

    /// Opens the tunnel, or asks first.
    private func startTunnel() {
        let id = server.id, port = info?.port ?? NetworkInfo.port(serverDir: root)
        TunnelPermission.shared.pressed(id, name: server.name) {
            Task {
                tunnelBusy = true
                defer { tunnelBusy = false }
                await TunnelManager.shared.start(serverID: id, port: port)
            }
        }
    }

    /// Refused twice: the button can't help any more, so say where it can be changed.
    @ViewBuilder private var tunnelBlocked: some View {
        if !tunnelStatus.running, TunnelPermission.shared.blocked(server.id) {
            CPBanner(tone: .neutral, icon: "lock", message: "You said no to opening servers to the internet, so OMNIServers has stopped asking.") {
                Button("Open Settings") { AppRouter.shared.destination = .settings }.cpButton(size: .sm)
            }
        }
    }

    private func copy(_ text: String) {
        Toasts.shared.copy(text, what: "Text")
    }

    private func copyInvite() {
        guard let recommended else { return }
        let worksAnywhere = viaTunnel || viaManual || upnp?.mapped == true
        copy(NetworkInvite.text(serverName: server.name, address: recommended, serverType: server.serverType,
                                mcVersion: server.mcVersion, worksAnywhere: worksAnywhere))
        inviteCopied = true
        Task {
            try? await Task.sleep(for: .milliseconds(1500))
            inviteCopied = false
        }
    }

    private func testLAN() async {
        let port = info?.port ?? NetworkInfo.port(serverDir: root)
        lanTestBusy = true
        defer { lanTestBusy = false }
        let local = await NetworkInfo.canConnect(host: "127.0.0.1", port: port)
        guard local else {
            lanTestResult = "Nothing is answering on port \(port). Start the server and wait until it says Running."
            return
        }
        guard let host = info?.lanIP else {
            lanTestResult = "The server answers on this Mac. OMNIServers could not find this Mac's LAN address, so check the network connection or use the tunnel."
            return
        }
        let lan = await NetworkInfo.canConnect(host: host, port: port)
        lanTestResult = lan
            ? "The server answers on \(host):\(port). People on this network can use that address; if they still cannot join, the network may isolate devices — try the tunnel or send the IT request below."
            : "The server runs, but is not answering on \(host):\(port). macOS Firewall or this network may be blocking it; try the tunnel or ask IT to allow the port."
    }
}

private struct ReachRow: View {
    enum State { case ok, warn, off }
    let symbol: String
    let label: String
    let detail: String
    let state: State

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint.opacity(0.15))
                Image(icon: symbol).font(CPIcon.micro()).foregroundStyle(tint)
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(label).font(CPFont.caption(.medium))
                    Circle().fill(tint).frame(width: 6, height: 6)
                }
                Text(detail).font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private var tint: Color {
        switch state {
        case .ok: CPColor.ok
        case .warn: CPColor.warn
        case .off: CPColor.inkGhost
        }
    }
}
