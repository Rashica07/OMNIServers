import SwiftUI
import AppKit

/// Live console: styled scrollback + a command field with real ↑/↓ history.
struct ConsoleView: View {
    let record: ServerRecord
    @Bindable var runtime: ServerRuntime
    @Environment(\.accessibilityReduceMotion) private var still
    /// Bubbles the crash banner's "Find X" action up to `ServerDetailShell`,
    /// which owns tab switching — jumps to Add-ons already searching for
    /// the missing dependency.
    var onFindDependency: (String) -> Void = { _ in }

    @State private var command = ""
    @State private var history: [String] = []
    @State private var historyIndex: Int?
    @State private var autoScroll = true
    @State private var filter = ""
    @State private var showFilter = false
    private enum Mode: String, CaseIterable { case live = "Live console", log = "Log file" }
    @State private var mode: Mode = .live

    @State private var log = LogTail()
    @State private var findings: [LogFinding] = []

    @State private var crash: CrashReport?
    @State private var crashDismissed = false
    @State private var suspectDisabled = false
    @State private var disablingSuspect = false

    private var filteredLines: [LogLine] {
        let f = filter.trimmingCharacters(in: .whitespaces).lowercased()
        guard !f.isEmpty else { return runtime.lines }
        return runtime.lines.filter { $0.text.lowercased().contains(f) }
    }

    private var errorCount: Int {
        filteredLines.count { ConsoleLineStyle.severity(of: $0.text, stream: $0.stream) == .error }
    }

    var body: some View {
        // One structure for both views: only the output changes, so the strip keeps its graph and the typed command stays.
        VStack(spacing: 0) {
            toolbar
            notices
            Group {
                if mode == .log { LogFileView(tail: log) { Task { await log.fetch(record) } } } else { liveOutput }
            }
            .frame(minHeight: 120)
            commandField
        }
        .onAppear { if let m = ConsolePicture.logText { mode = .log; log.text = m }; readFindings() }
        .onChange(of: runtime.snapshot.status) { readFindings() }
        .onChange(of: log.text) { if mode == .log { readFindings() } }
        .onChange(of: mode) { readFindings() }
        .task(id: "\(record.id)-\(mode)-\(runtime.isRunning)") {
            guard mode == .log, ConsolePicture.logText == nil else { return }
            await log.fetch(record)
            while runtime.isRunning, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { return }
                await log.fetch(record)
            }
        }
        .task(id: "\(record.id)-\(runtime.snapshot.status == .crashed)") {
            guard runtime.snapshot.status == .crashed else { return }
            crash = CrashReports.latest(serverDir: URL(fileURLWithPath: record.path))
            crashDismissed = false
            suspectDisabled = false
        }
    }

    /// What the log says is wrong, the same as the Windows/Linux app: worked out when the state changes, not on every line.
    private func readFindings() {
        let text = mode == .log ? (log.text ?? "") : runtime.lines.suffix(500).map(\.text).joined(separator: "\n")
        findings = LogAnalyzer.analyze(text).filter { $0.id != "eula" }
    }

    private var modePicker: some View {
        CPSegmentedPicker(selection: $mode, labels: [(.live, "Live"), (.log, "Log file")]).frame(width: 180)
    }

    /// One row of tools. The line count gives way first when the page is narrow.
    private var toolbar: some View {
        HStack(spacing: 6) {
            modePicker
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                tools(count: true)
                tools(count: false)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private func tools(count: Bool) -> some View {
        HStack(spacing: 6) {
            if mode == .live, errorCount > 0 {
                Text("\(errorCount) error\(errorCount > 1 ? "s" : "")")
                    .font(CPFont.text(11, weight: .semibold)).foregroundStyle(CPTone.bad.fg)
                    .padding(.horizontal, 8).frame(height: 20)
                    .background(CPTone.bad.bg, in: CPPill)
                    .fixedSize()
            }
            if count {
                Text(mode == .live ? "\(filteredLines.count) line\(filteredLines.count == 1 ? "" : "s")\(filter.isEmpty ? "" : " of \(runtime.lines.count)")" : "last 500 lines")
                    .font(CPFont.text(11)).foregroundStyle(CPColor.inkFaint).monospacedDigit().lineLimit(1).fixedSize()
            }
            CPSearchField(prompt: "Filter…", text: $filter, small: true).frame(minWidth: 80, idealWidth: 90, maxWidth: 180)
            IconButton(icon: "copy", size: 28, help: "Copy the visible output") {
                Toasts.shared.copy(mode == .live ? filteredLines.map(\.text).joined(separator: "\n") : log.text ?? "", what: mode == .live ? "Console" : "Log")
            }
            if mode == .live {
                IconButton(icon: "trash", size: 28, help: "Clear the view") { runtime.clearConsole() }
            } else {
                IconButton(icon: "refresh", size: 28, help: "Refresh now") { Task { await log.fetch(record) } }
            }
            IconButton(icon: "folder-open", size: 28, help: "Open the logs folder") {
                NSWorkspace.shared.open(URL(fileURLWithPath: record.path).appending(path: "logs"))
            }
        }
    }

    /// What stands between the tools and the output: the health strip, then anything that needs a word.
    private var notices: some View {
        VStack(alignment: .leading, spacing: 6) {
            if runtime.isRunning {
                HealthStripView(record: record, pid: runtime.snapshot.pid, isRunning: runtime.isRunning)
            }
            if mode == .log, !runtime.isRunning {
                Text("The server isn't running, so this is a snapshot.").font(CPFont.text(12)).foregroundStyle(CPColor.inkFaint).padding(.leading, 4)
            }
            if runtime.snapshot.needsEULA { eulaBanner }
            if runtime.snapshot.reattached {
                CPBanner(tone: .neutral, title: "Reattached after a restart", icon: "link",
                         message: "Output from before now wasn't captured. Stop and Players still work.")
            }
            if runtime.snapshot.status == .crashed, !runtime.snapshot.needsEULA, !crashDismissed { crashBanner }
            // Room is short: one finding beside another notice, two on their own.
            ForEach(findings.prefix(runtime.snapshot.needsEULA || runtime.snapshot.reattached || runtime.snapshot.status == .crashed ? 1 : 2)) { f in
                CPBanner(tone: f.severity == .error ? .bad : .warn, title: f.title, message: f.advice)
                    .transition(still ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        // what the log says is wrong slides in, as it did before the redesign
        .cpListMotion(findings.map(\.id))
    }

    // MARK: - Crash banner

    private var crashBanner: some View {
        CPBanner(tone: .bad, title: runtime.snapshot.exitCode.map { "Server crashed (exit code \($0))" } ?? "Server crashed",
                 message: crash?.headline, below: true) {
            HStack(spacing: 6) {
                if ModsManager.loaderUsesMods(record.serverType), let suspect = crash?.suspect, suspect.hasSuffix(".jar") {
                    Button(suspectDisabled ? "Disabled" : (disablingSuspect ? "Disabling…" : "Disable it")) {
                        Task { await disableSuspect(suspect) }
                    }
                    .cpButton(size: .sm, busy: disablingSuspect).disabled(suspectDisabled)
                }
                if let dep = crash?.missingDependency {
                    Button("Find \(dep.modID)") { onFindDependency(dep.modID) }.cpButton(size: .sm)
                }
                Button("Start again") {
                    do { try runtime.start(record: record) }
                    catch { runtime.push(.system, error.localizedDescription) }
                }
                .cpButton(size: .sm)
                IconButton(icon: "x", size: 26, help: "Dismiss") { crashDismissed = true }
            }
        }
    }

    private func disableSuspect(_ jarName: String) async {
        disablingSuspect = true
        defer { disablingSuspect = false }
        do {
            try ModsManager.setEnabled(serverDir: URL(fileURLWithPath: record.path), name: jarName, enable: false)
            suspectDisabled = true
        } catch {
            runtime.push(.system, "Couldn't disable \(jarName): \(error.localizedDescription)")
        }
    }

    private var liveOutput: some View {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(filteredLines) { line in
                            Text(ConsoleLineStyle.attributed(line))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                                .id(line.id)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
                .overlay { if filteredLines.isEmpty { emptyState.allowsHitTesting(false) } }
                .consoleWell()
                // Following stops only when *you* scroll up (the offset moves up), never because new lines grew the content
                // before the follow-scroll landed. Reaching the bottom again resumes it.
                .onScrollGeometryChange(for: ScrollFollow.self) { geo in
                    ScrollFollow(offsetY: geo.contentOffset.y,
                                 nearBottom: geo.contentOffset.y + geo.containerSize.height >= geo.contentSize.height - 40)
                } action: { old, new in
                    if new.nearBottom { autoScroll = true } else if new.offsetY < old.offsetY - 1 { autoScroll = false }
                }
                .onChange(of: filteredLines.last?.id) { _, newValue in
                    guard autoScroll, let newValue else { return }
                    proxy.scrollTo(newValue, anchor: .bottom)
                }
                .onAppear {
                    if let last = filteredLines.last?.id { proxy.scrollTo(last, anchor: .bottom) }
                }
                .overlay(alignment: .bottomTrailing) {
                    if !autoScroll {
                        JumpToLatest {
                            autoScroll = true
                            if let last = filteredLines.last?.id { withAnimation { proxy.scrollTo(last, anchor: .bottom) } }
                        }
                        .padding(.trailing, 26).padding(.bottom, 10)
                    }
                }
            }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(icon: "terminal").font(.system(size: 22))
            Text(emptyMessage).font(CPFont.text(12)).multilineTextAlignment(.center)
        }
        .foregroundStyle(CPColor.consoleFaint)
        .padding(24)
    }

    private var emptyMessage: String {
        if !filter.isEmpty { return "No lines match that filter." }
        return runtime.isRunning ? "Waiting for the server to say something…" : "Start the server and its output shows up here."
    }

    private var eulaBanner: some View {
        CPBanner(tone: .warn, title: "Minecraft's EULA hasn't been accepted", message: "The server won't start until you accept it.") {
            HStack(spacing: 6) {
                Button("Read it", icon: "external-link") { NSWorkspace.shared.open(Eula.url) }.cpButton(size: .sm).help(Eula.url.absoluteString)
                Button("Accept EULA") { try? runtime.acceptEULA(record: record) }.cpButton(.primary, size: .sm)
            }
            .fixedSize()
        }
    }

    private var commandField: some View {
        HStack(spacing: 8) {
            TextField(cp: runtime.snapshot.reattached ? "Unavailable — reattached, no stdin" : runtime.isRunning ? "Type a command — say hi, op Steve, whitelist add…" : "Start the server to send commands", text: $command)
                .textFieldStyle(.cp)
                .font(.system(size: 12, design: .monospaced))
                .disabled(!runtime.isRunning || runtime.snapshot.reattached)
                .onSubmit(send)
                // Up and down go through the commands already sent.
                .onKeyPress(.upArrow) { recallHistory(offset: -1); return .handled }
                .onKeyPress(.downArrow) { recallHistory(offset: 1); return .handled }
            Button("Send", action: send)
                .cpButton(.primary)
                .disabled(!runtime.isRunning || runtime.snapshot.reattached)
        }
        .padding(.horizontal, 16)
        .frame(height: ConsoleChrome.composer)
    }

    private func send() {
        let text = command.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, runtime.isRunning else { return }
        do {
            try runtime.writeStdin(text)
            runtime.push(.system, "> \(text)")
            history.append(text)
            if history.count > 200 { history.removeFirst(history.count - 200) }
            historyIndex = nil
            command = ""
        } catch {
            runtime.push(.system, error.localizedDescription)
        }
    }

    private func recallHistory(offset: Int) {
        guard !history.isEmpty else { return }
        let next: Int
        switch historyIndex {
        case nil:
            next = offset < 0 ? history.count - 1 : history.count
        case .some(let cur):
            next = cur + offset
        }
        if next < 0 {
            historyIndex = 0
        } else if next >= history.count {
            historyIndex = nil
            command = ""
            return
        } else {
            historyIndex = next
        }
        if let i = historyIndex { command = history[i] }
    }
}

/// For pictures only: the log file's text, so a picture can show that view (it doesn't wait for `.task`).
enum ConsolePicture { @MainActor static var logText: String? }

/// The line you type in, on Console and Chat. Low enough that a toast (`ToastOverlay.bottom`) never lies over it.
enum ConsoleChrome { static let composer: CGFloat = 64 }

extension View {
    /// The box the output stands in: the console colour, dark in both themes.
    func consoleWell() -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return background(CPColor.console, in: shape).clipShape(shape).overlay(shape.strokeBorder(CPColor.line, lineWidth: 1)).padding(.horizontal, 16)
    }
}

/// Lies over the output, so it has its own solid ground. Not crimson: Send is the one main button here.
struct JumpToLatest: View {
    let action: () -> Void
    var body: some View {
        Button("Jump to latest", icon: "arrow-down", action: action)
            .cpButton(size: .sm)
            .background(CPColor.solid, in: CPPill)
    }
}

/// Scroll position facts for the console/log follow logic.
struct ScrollFollow: Equatable {
    var offsetY: CGFloat
    var nearBottom: Bool
}
