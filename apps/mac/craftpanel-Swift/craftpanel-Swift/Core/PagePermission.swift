import Foundation

/// The questions of docs/design.md section 9 whose buttons sit on a page: asked the first time the button is pressed,
/// never by the app on its own. A yes is remembered. A no is not counted, because nothing happens without pressing
/// again. Like the tunnel's, this is the app's own promise, not a lock in macOS.
nonisolated enum PageAsk: Equatable, Sendable {
    case playit(server: String)
    case routerPort(Int)
    case otherDevices
    case lidClosed

    var key: String {
        switch self {
        case .playit: "omni.allow.playit"
        case .routerPort(let port): "omni.allow.port.\(port)"
        case .otherDevices: "omni.allow.otherDevices"
        case .lidClosed: "omni.allow.lidClosed"
        }
    }

    var icon: String {
        switch self {
        case .playit: "link"
        case .routerPort: "globe"
        case .otherDevices: "smartphone"
        case .lidClosed: "zap"
        }
    }

    var title: String {
        switch self {
        case .playit(let server): "Use Playit for \(server)?"
        case .routerPort(let port): "Open port \(String(port)) on your router?"
        case .otherDevices: "Let other devices control your servers?"
        case .lidClosed: "Keep running with the lid closed?"
        }
    }

    var message: String {
        switch self {
        case .playit:
            "Friends anywhere can then join through playit.gg, another company's free service. OMNIServers downloads their helper and you link a free Playit account. It runs only while the server runs."
        case .routerPort:
            "OMNIServers asks your router to send that port to this computer, so friends anywhere can reach the server."
        case .otherDevices:
            "Phones and computers on your network can then start, stop and send commands to your servers, if they have your token. Your computer may ask about the network too."
        case .lidClosed:
            "The Mac won't sleep when you close the lid, until you switch this back. Next it asks for your Mac password. Keep it plugged in and somewhere it can breathe."
        }
    }
}

@MainActor
final class PagePermission {
    /// Tests never read or change what was answered on this Mac.
    static let shared = PagePermission(defaults: isRunningUnitTests ? TunnelPermission.scratchDefaults("omni.tests.page") : .standard)

    private let defaults: UserDefaults
    init(defaults: UserDefaults) { self.defaults = defaults }

    func allowed(_ ask: PageAsk) -> Bool { defaults.bool(forKey: ask.key) }

    /// Someone who already turned the thing on has answered.
    func allow(_ ask: PageAsk) { defaults.set(true, forKey: ask.key) }

    /// Does it straight away when it was allowed before (nothing to show), or hands back the question to put on screen.
    func request(_ ask: PageAsk, then: @escaping () -> Void) -> PageGrant? {
        guard !allowed(ask) else { then(); return nil }
        return PageGrant(ask: ask) { [weak self] in
            self?.allow(ask)
            then()
        }
    }
}

/// A question on screen and what "Allow" does.
struct PageGrant: Identifiable {
    let id = UUID()
    let ask: PageAsk
    let allow: () -> Void
}
