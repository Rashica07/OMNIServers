import Foundation
import Network

/// The engine's own control channel (Minecraft's Server Management Protocol: JSON-RPC over a WebSocket),
/// open to this Mac only and locked with a random key. Unlike the console it answers: a save says whether
/// it worked, and it still works after OMNIServers was closed and opened again.
nonisolated enum OmniHostControl {
    struct Endpoint: Sendable, Equatable {
        var port: UInt16
        var secret: String
    }

    enum Failure: LocalizedError {
        case noAnswer
        case refused(String)
        var errorDescription: String? {
            switch self {
            case .noAnswer: "The server didn't answer."
            case .refused(let m): m
            }
        }
    }

    static func newSecret() -> String {
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<40).map { _ in chars.randomElement()! })   // SystemRandomNumberGenerator is cryptographic
    }

    /// A port nothing uses right now.
    static func freePort() -> UInt16? {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var a = sockaddr_in()
        a.sin_family = sa_family_t(AF_INET)
        a.sin_addr.s_addr = inet_addr("127.0.0.1")
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let ok = withUnsafeMutablePointer(to: &a) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, len) == 0 && getsockname(fd, $0, &len) == 0 }
        }
        return ok ? UInt16(bigEndian: a.sin_port) : nil
    }

    static func isAlive(_ e: Endpoint) async -> Bool {
        (try? await call(e, "minecraft:server/status", timeout: 15)) != nil
    }

    /// Returns once the world is written; throws with the engine's reason when it isn't.
    static func save(_ e: Endpoint, timeout: TimeInterval = 180) async throws { try await call(e, "minecraft:server/save", params: "[true]", timeout: timeout) }
    // Not used on purpose: `server/stop` never finishes on engine 0.2.2, and nothing in the engine reads
    // what `serversettings/autosave/set` stores (0.2.2 and 0.3.1). Stopping and pausing go another way.

    /// Does the game port still answer the question a player's server list asks?
    static func answersPing(port: UInt16) async -> Bool {
        guard let p = NWEndpoint.Port(rawValue: port) else { return false }
        let host = Array("127.0.0.1".utf8)
        // Handshake (any protocol version, next: status), then the status request.
        let body: [UInt8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0x0F, UInt8(host.count)] + host + [UInt8(port >> 8), UInt8(port & 0xFF), 0x01]
        let bytes = Data([UInt8(body.count)] + body + [0x01, 0x00])
        return (try? await withCheckedThrowingContinuation { c in
            Call(NWConnection(host: "127.0.0.1", port: p, using: .tcp), request: "", raw: bytes, timeout: 10, c).start()
        }) != nil
    }

    @discardableResult
    static func call(_ e: Endpoint, _ method: String, params: String? = nil, timeout: TimeInterval) async throws -> String {
        guard let url = URL(string: "ws://127.0.0.1:\(e.port)/") else { throw Failure.noAnswer }
        let ws = NWProtocolWebSocket.Options()
        ws.autoReplyPing = true
        ws.setAdditionalHeaders([("Authorization", "Bearer \(e.secret)")])
        let p = NWParameters.tcp
        p.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        let request = #"{"jsonrpc":"2.0","id":1,"method":"\#(method)""# + (params.map { #","params":\#($0)"# } ?? "") + "}"
        return try await withCheckedThrowingContinuation { c in
            Call(NWConnection(to: .url(url), using: p), request: request, timeout: timeout, c).start()
        }
    }

    /// One question and its answer. Everything runs on `queue`, so the state needs no lock.
    private final class Call: @unchecked Sendable {
        private let connection: NWConnection
        private let request: String
        /// Plain bytes to send instead; any reply at all is the answer.
        private let raw: Data?
        private let timeout: TimeInterval
        private let queue = DispatchQueue(label: "omnihost.control")
        private var continuation: CheckedContinuation<String, Error>?

        init(_ c: NWConnection, request: String, raw: Data? = nil, timeout: TimeInterval, _ continuation: CheckedContinuation<String, Error>) {
            connection = c; self.request = request; self.raw = raw; self.timeout = timeout; self.continuation = continuation
        }

        func start() {
            connection.stateUpdateHandler = { [self] state in
                switch state {
                case .ready where raw != nil:
                    connection.send(content: raw, completion: .contentProcessed { [self] e in
                        if e != nil { finish(.failure(Failure.noAnswer)) }
                    })
                    connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [self] data, _, _, _ in
                        finish(data?.isEmpty == false ? .success("") : .failure(Failure.noAnswer))
                    }
                case .ready:
                    let ctx = NWConnection.ContentContext(identifier: "rpc", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
                    connection.send(content: Data(request.utf8), contentContext: ctx, isComplete: true, completion: .contentProcessed { [self] e in
                        if e != nil { finish(.failure(Failure.noAnswer)) }
                    })
                    receive()
                case .waiting, .failed: finish(.failure(Failure.noAnswer))
                default: break
                }
            }
            queue.asyncAfter(deadline: .now() + timeout) { [self] in finish(.failure(Failure.noAnswer)) }
            connection.start(queue: queue)
        }

        private func receive() {
            connection.receiveMessage { [self] data, _, _, error in
                guard continuation != nil else { return }
                guard error == nil, let data, !data.isEmpty else { return finish(.failure(Failure.noAnswer)) }
                // Notifications ("saving", "saved") arrive on the same line; only our answer has our id.
                if let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], o["id"] as? Int == 1 {
                    if let err = o["error"] as? [String: Any] {
                        finish(.failure(Failure.refused(err["data"] as? String ?? err["message"] as? String ?? "The server refused.")))
                    } else { finish(.success(String(decoding: data, as: UTF8.self))) }
                    return
                }
                receive()
            }
        }

        private func finish(_ r: Result<String, Error>) {
            guard let c = continuation else { return }
            continuation = nil
            connection.stateUpdateHandler = nil
            connection.cancel()
            c.resume(with: r)
        }
    }
}
