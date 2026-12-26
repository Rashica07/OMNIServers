import SwiftUI

/// In-game chat, natively: who's online, the conversation (plus joins,
/// leaves and advancements), and a box that talks to everyone in-game as
/// "<Host> …". Built from the console stream — no plugin needed.
struct ChatView: View {
    let server: ServerRecord
    let runtime: ServerRuntime

    @State private var draft = ""
    @State private var error: String?
    @State private var follow = true
    @AppStorage("cp.chatName") private var chatName = "Host"

    var body: some View {
        VStack(spacing: 0) {
            onlineStrip
            messages
            composer
        }
        .task { await runtime.loadChatHistory(serverDir: URL(fileURLWithPath: server.path)) }
    }

    // MARK: - Online

    private var onlineStrip: some View {
        HStack(spacing: 10) {
            StatusMarker(color: runtime.isRunning ? CPColor.ok : CPColor.inkGhost, lit: runtime.isRunning, size: 8)
            Text(runtime.isRunning ? "\(runtime.online.count) online" : "Server offline")
                .font(CPFont.text(12, weight: .semibold)).foregroundStyle(CPColor.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(runtime.isRunning ? runtime.online : [], id: \.self) { name in
                        HStack(spacing: 5) {
                            PlayerAvatar(name: name, size: 16)
                            Text(name).font(CPFont.text(11.5)).foregroundStyle(CPColor.inkDim)
                        }
                        .padding(.leading, 3).padding(.trailing, 8).padding(.vertical, 3)
                        .background(CPColor.surface3, in: Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
        .frame(minHeight: 64)
    }

    // MARK: - Messages

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if runtime.chat.isEmpty {
                        CPEmptyState(icon: "message-circle", title: "No chat yet",
                                     message: "Messages, joins and advancements from this server show up here live.", compact: true)
                            .padding(.top, 40)
                    }
                    ForEach(runtime.chat) { entry in
                        ChatRow(entry: entry).id(entry.id)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
            }
            .consoleWell()
            .onScrollGeometryChange(for: ScrollFollow.self) { geo in
                ScrollFollow(offsetY: geo.contentOffset.y,
                             nearBottom: geo.contentOffset.y + geo.containerSize.height >= geo.contentSize.height - 40)
            } action: { old, new in
                if new.nearBottom { follow = true } else if new.offsetY < old.offsetY - 1 { follow = false }
            }
            .onChange(of: runtime.chat.last?.id) { _, id in
                if follow, let id { proxy.scrollTo(id, anchor: .bottom) }
            }
            .onAppear { if let id = runtime.chat.last?.id { proxy.scrollTo(id, anchor: .bottom) } }
            .overlay(alignment: .bottomTrailing) {
                if !follow {
                    JumpToLatest {
                        follow = true
                        if let id = runtime.chat.last?.id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
                    }
                    .padding(.trailing, 26).padding(.bottom, 10)
                }
            }
        }
    }

    // MARK: - Composer

    private var composer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let error { CPBanner(tone: .bad, message: error).padding(.horizontal, 16).padding(.top, 8) }
            HStack(spacing: 8) {
                TextField(cp: runtime.isRunning ? "Message everyone as <\(effectiveName)>…" : "Start the server to chat", text: $draft)
                    .textFieldStyle(.cp)
                    .font(CPFont.text(14))
                    .onSubmit { send() }
                    .disabled(!runtime.isRunning)
                Button("Send", icon: "arrow-up") { send() }
                    .cpButton(.primary)
                    .disabled(!runtime.isRunning || draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 16)
            .frame(height: ConsoleChrome.composer)
        }
    }

    private var effectiveName: String {
        let n = chatName.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "Host" : String(n.prefix(32))
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, runtime.isRunning else { return }
        draft = ""
        error = nil
        Task {
            do { try await runtime.sendChat(text, as: effectiveName, record: server) } catch {
                self.error = error.localizedDescription
                draft = text
            }
        }
    }
}

private struct ChatRow: View {
    let entry: ChatEntry

    var body: some View {
        switch entry.kind {
        case .chat, .mine, .broadcast:
            HStack(alignment: .top, spacing: 8) {
                if entry.kind == .broadcast {
                    Image(icon: "zap").font(.system(size: 11)).foregroundStyle(CPColor.consoleWarn).frame(width: 22, height: 22)
                } else {
                    PlayerAvatar(name: entry.who, size: 22)
                }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(entry.kind == .broadcast ? "[\(entry.who)]" : entry.who)
                            .font(CPFont.text(12, weight: .semibold))
                                .foregroundStyle(entry.kind == .mine ? CPColor.consoleAccent : CPColor.consoleInk)
                        if entry.kind == .mine { Text("you").font(CPFont.text(10)).foregroundStyle(CPColor.consoleFaint) }
                        Text(entry.date, format: .dateTime.hour().minute()).font(CPFont.text(10)).foregroundStyle(CPColor.consoleFaint)
                    }
                    Text(entry.text).font(CPFont.text(13)).foregroundStyle(CPColor.consoleInk).textSelection(.enabled)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 5)
        case .join, .leave, .advancement:
            HStack(spacing: 6) {
                Image(icon: entry.kind == .join ? "user-plus" : entry.kind == .leave ? "user" : "sparkle")
                    .foregroundStyle(entry.kind == .join ? CPColor.consoleOk : entry.kind == .leave ? CPColor.consoleFaint : CPColor.consoleWarn)
                Text(entry.kind == .advancement ? "**\(entry.who)** made the advancement **\(entry.text)**" : "**\(entry.who)** \(entry.text)")
                    .foregroundStyle(CPColor.consoleDim)
                Text(entry.date, format: .dateTime.hour().minute()).foregroundStyle(CPColor.consoleFaint)
            }
            .font(CPFont.text(11.5))
            .padding(.vertical, 3)
            .padding(.leading, 30)
        }
    }
}

/// Initial on a colour picked from the name — stable across launches, no
/// third-party skin service contacted.
struct PlayerAvatar: View {
    let name: String
    var size: CGFloat = 20

    var body: some View {
        Text(String(name.trimmingCharacters(in: CharacterSet(charactersIn: ".*")).prefix(1)).uppercased())
            .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Self.color(for: name), in: RoundedRectangle(cornerRadius: size * 0.25))
    }

    static func color(for name: String) -> Color {
        var h: UInt32 = 5381
        for b in name.lowercased().utf8 { h = (h &* 33) &+ UInt32(b) }
        return Color(hue: Double(h % 360) / 360, saturation: 0.55, brightness: 0.78)
    }
}
