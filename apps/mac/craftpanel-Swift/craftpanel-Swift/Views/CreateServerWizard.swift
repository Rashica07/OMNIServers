import SwiftUI
import SwiftData

/// The "New server" window: one way through it for every kind of server (docs/design.md, section 7). It only draws
/// `CreateModel`; the choices and words are in `CreateFlow`. `CreateWizardWindow.axaml` in the Windows/Linux app looks
/// the same.
struct CreateServerWizard: View {
    let onCreated: (ServerRecord) -> Void
    @State private var model: CreateModel
    @Query private var servers: [ServerRecord]
    @Environment(ProcessManager.self) private var processes
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still

    init(_ start: CreateModel.Start = .own, onCreated: @escaping (ServerRecord) -> Void) {
        self.init(CreateModel(start), onCreated: onCreated)
    }
    /// For tests and pictures.
    init(_ model: CreateModel, onCreated: @escaping (ServerRecord) -> Void) {
        _model = State(initialValue: model); self.onCreated = onCreated
    }

    /// 700 by 720, and lower on a small screen.
    static func height(screen: CGFloat) -> CGFloat { min(720, max(520, screen - 80)) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Group {
                switch model.step {
                case .type: CreateTypeStep(model: model)
                case .version: CreateVersionStep(model: model)
                case .mode: CreateModeStep(model: model)
                case .pack: CreatePackStep(model: model)
                case .setup: CreateSetupStep(model: model)
                case .working: working
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .id(model.step)
            .transition(.cpPage(still: still))
            if model.step != .working { footer }
        }
        .animation(CPMotion.hover, value: model.step)
        .frame(minWidth: 560, idealWidth: 700, minHeight: 520, idealHeight: Self.height(screen: NSScreen.main?.visibleFrame.height ?? 900))
        .background(CPColor.solid)
        .interactiveDismissDisabled(model.step == .working)
        .sheet(isPresented: Binding(get: { model.question != nil }, set: { if !$0 { model.question = nil } })) { CreateQuestionView(model: model) }
        .onAppear {
            fill()
            model.done = { onCreated($0); dismiss() }
            model.appeared()
        }
        .onChange(of: servers.count) { fill() }
    }

    /// What the model has to know about the servers that are already there.
    private func fill() {
        model.hasServers = !servers.isEmpty
        model.takenPorts = Set(servers.map { NetworkInfo.port(serverDir: URL(fileURLWithPath: $0.path)) })
        model.othersMB = servers.filter { processes.isRunning($0.id) }.reduce(0) { $0 + Int($1.ramMB) }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.title).font(CPFont.display(24)).tracking(-0.48).foregroundStyle(CPColor.ink).lineLimit(1).accessibilityAddTraits(.isHeader)
                Text(CreateFlow.hint(model.step)).font(CPFont.text(13)).foregroundStyle(CPColor.inkDim)
            }
            Spacer(minLength: 0)
            if model.step != .working {
                Button { dismiss() } label: {
                    Image(icon: "x").font(.system(size: 14, weight: .semibold)).foregroundStyle(CPColor.inkDim)
                        .frame(width: 32, height: 32).background(CPColor.surface3, in: Circle())
                }
                .cpTap(radius: 16).iconHelp("Close").keyboardShortcut(.cancelAction)
            }
        }
        .padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 16)
    }

    private var footer: some View {
        VStack(spacing: 12) {
            if model.step == .setup {
                if let error = model.error { CPBanner(tone: .bad, title: "Couldn't create the server", message: error) }
                if model.refused { CPBanner(tone: .warn, title: "Nothing was created", message: CreatePermission.refused) }
                if CreateFlow.needsEula(model.choice) { EulaRow(accepted: $model.eula) }
            }
            CreateStepBar(count: model.steps.count, at: model.place, missing: model.missing, last: model.last, enterGoesOn: model.step != .pack,
                          back: model.back, next: model.next)
        }
        .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 24)
    }

    private var working: some View {
        VStack(spacing: 20) {
            // the picture breathes while the server is being made
            LogoMark(size: 72)
                .phaseAnimator(still ? [1.0] : [1.0, 0.45]) { mark, shown in mark.opacity(shown) } animation: { _ in .easeInOut(duration: 1.1) }
            CPProgressBar(share: model.progress.pct.map { Double($0) / 100 }).frame(maxWidth: 360)
            Text(model.progress.line).font(CPFont.text(13)).foregroundStyle(CPColor.inkDim).monospacedDigit().multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The steps

private struct CreateTypeStep: View {
    let model: CreateModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(CreateFlow.groups, id: \.title) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(group.title).font(CPFont.text(12, weight: .medium)).foregroundStyle(CPColor.inkFaint).accessibilityAddTraits(.isHeader)
                        CreateBlock(rows: group.rows, items: group.choices, chosen: group.choices.firstIndex { $0.id == model.choice }) { c, corners, on in
                            CreateCard(choice: c, on: on, cannot: CreateFlow.cannot(c.id, mac: true), corners: corners) { model.choose(c.id) } next: { model.next() }
                        }
                    }
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 2)
        }
    }
}

private struct CreateModeStep: View {
    let model: CreateModel

    var body: some View {
        ScrollView {
            CreateBlock(rows: [2, 2], items: CreateFlow.gameModes, chosen: CreateFlow.gameModes.firstIndex(of: model.mode)) { m, corners, on in
                CreateCard(choice: .init(id: m.id, name: m.name, icon: m.icon, blurb: m.blurb), on: on, corners: corners) { model.choose(m) } next: { model.next() }
            }
            .padding(.horizontal, 24).padding(.vertical, 2)
        }
    }
}

private struct CreateVersionStep: View {
    @Bindable var model: CreateModel

    var body: some View {
        let shown = model.shownVersions
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                CPSearchField(prompt: "Search versions", text: $model.versionQuery)
                Toggle("Test versions too", isOn: $model.unstable).toggleStyle(.cpCheck).fixedSize()
            }
            if model.loadingVersions {
                CPSkeleton(rows: 6).accessibilityLabel("Loading versions")
            } else if let error = model.versionsError {
                CPBanner(tone: .bad, title: "Couldn't load the versions", message: error) {
                    Button("Try again") { Task { await model.loadVersions(again: true) } }.cpButton(size: .sm)
                }
            } else if shown.isEmpty {
                CPEmptyState(icon: "search", title: "No version found", message: "Try a shorter number, or tick “Test versions too”.", compact: true)
            } else {
                CreateRows(items: shown, chosen: shown.firstIndex { $0.id == model.version }) { v, on, corners in
                    CreateRow(on: on, height: 46, corners: corners) { model.choose(version: v.id) } next: { model.next() } content: {
                        Text(v.id).font(CPFont.text(14, weight: on ? .semibold : .medium)).monospacedDigit().foregroundStyle(CPColor.ink)
                        if v.kind != "release" { CPTag(v.kind) }
                    }
                }
            }
        }
        .padding(.horizontal, 24)
    }
}

private struct CreatePackStep: View {
    @Bindable var model: CreateModel

    var body: some View {
        VStack(spacing: 12) {
            CPSearchField(prompt: "Search modpacks, then press Enter", text: $model.packQuery) { Task { await model.searchPacks() } }
            if model.loadingPacks {
                CPSkeleton(rows: 6).accessibilityLabel("Searching")
            } else if let error = model.packsError {
                CPBanner(tone: .bad, title: "Couldn't reach Modrinth", message: error) {
                    Button("Try again") { Task { await model.searchPacks() } }.cpButton(size: .sm)
                }
            } else if model.packs.isEmpty {
                CPEmptyState(icon: "package", title: "No modpack found", message: "Try another word.", compact: true)
            } else {
                CreateRows(items: model.packs, chosen: model.packs.firstIndex { $0.id == model.pack?.id }) { p, on, corners in
                    CreateRow(on: on, height: 72, corners: corners) { model.choose(p) } next: { model.next() } content: {
                        AsyncImage(url: p.iconURL.flatMap(URL.init(string:))) { $0.resizable() } placeholder: { CPColor.surface3 }
                            .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.title).font(CPFont.text(14, weight: .semibold)).foregroundStyle(CPColor.ink).lineLimit(1)
                            Text(p.description).font(CPFont.text(12)).foregroundStyle(CPColor.inkDim).lineLimit(2)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 24)
    }
}

private struct CreateSetupStep: View {
    @Bindable var model: CreateModel

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                SettingsCard(title: "Setup", symbol: "sliders") {
                    CPField(label: "Name") { TextField(cp: "My server", text: $model.name).textFieldStyle(.cp) }
                    CPField(label: "Where it goes") {
                        HStack(spacing: 8) {
                            Text(verbatim: model.dir.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                                .font(CPFont.mono(12)).foregroundStyle(CPColor.inkDim).lineLimit(1).truncationMode(.middle)
                                .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: CPControl.height, alignment: .leading)
                                .modifier(CPFieldBox()).help(model.dir.path)
                            Button("Change…") { if let url = pickFolder() { model.parent = url } }.cpButton()
                        }
                    }
                    if CreateFlow.needsJava(model.choice) {
                        CPField(label: "Java", hint: "Leave it as it is: OMNIServers finds the right Java, and installs it if you have none.") {
                            TextField(cp: "java", text: $model.javaPath).font(CPFont.mono(12)).textFieldStyle(.cp)
                        }
                    }
                }
                if CreateFlow.needsJava(model.choice) {
                    SettingsCard(title: "Memory", symbol: "memory") {
                        RamPicker(ramMB: $model.ramMB, kind: model.ramKind, players: $model.players, follows: $model.followsMemory, otherAllocatedMB: model.othersMB)
                    }
                }
                if CreateFlow.hasWorldSettings(model.choice) { world }
            }
            .padding(.horizontal, 24).padding(.vertical, 2)
        }
    }

    private var world: some View {
        SettingsCard(title: "Your world", symbol: "globe") {
            CPField(label: "Seed", hint: "The number a world grows from. Empty means a surprise.") { TextField("", text: $model.world.seed).textFieldStyle(.cp) }
            HStack(alignment: .top, spacing: 12) {
                CPField(label: "Game mode") {
                    CPSelect(label: "Game mode", selection: $model.world.gamemode, options: ["survival", "creative", "adventure", "spectator"], capitalized: true)
                }
                CPField(label: "Difficulty") {
                    CPSelect(label: "Difficulty", selection: $model.world.difficulty, options: ["peaceful", "easy", "normal", "hard"], capitalized: true)
                }
                CPField(label: "Most players") { CPStepper(value: $model.world.maxPlayers, range: 1...1000, label: "Most players", tall: true) }.fixedSize()
            }
            CPField(label: "Message", hint: "Your friends see it under the server's name in their list.") {
                TextField(cp: "A Minecraft Server", text: $model.world.motd).textFieldStyle(.cp)
            }
        }
    }

    private func pickFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.prompt = "Choose"; panel.message = "Where should the server's folder go?"
        return panel.runModal() == .OK ? panel.url : nil
    }
}

// MARK: - The parts

/// A block of cards to choose one from.
private struct CreateBlock<Item: Identifiable, Card: View>: View {
    let rows: [Int]
    let items: [Item]
    let chosen: Int?
    @ViewBuilder let card: (Item, RectangleCornerRadii, Bool) -> Card

    var body: some View {
        let corners = CPCorners.block(rows, chosen: chosen)
        CPBlock(rows: rows) { ForEach(Array(items.enumerated()), id: \.element.id) { i, item in card(item, corners[i], i == chosen) } }
    }
}

/// Rows to choose one from, 3 apart, with the corners of the sidebar.
private struct CreateRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let chosen: Int?
    @ViewBuilder let row: (Item, Bool, RectangleCornerRadii) -> Row

    var body: some View {
        ScrollView {
            LazyVStack(spacing: CPSidebar.gap) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    let c = CPCorners.column(i, of: items.count, chosen: chosen, pill: CPSidebar.rowHeight / 2)
                    row(item, i == chosen, .init(top: c.top, bottom: c.bottom))
                }
            }
            .padding(.bottom, 2)
        }
    }
}

/// The tick at the right of what is chosen, so it isn't told by the colour alone.
private struct ChosenTick: View {
    let on: Bool
    var body: some View {
        Image(icon: "check").font(.system(size: 12, weight: .bold)).foregroundStyle(CPColor.solid)
            .frame(width: 20, height: 20).background(CPColor.ink, in: Circle()).opacity(on ? 1 : 0)
    }
}

/// just UI's `is-selected` round anything that can be chosen.
private struct ChoiceSurface: ViewModifier {
    let on: Bool
    let corners: RectangleCornerRadii
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        let shape = UnevenRoundedRectangle(cornerRadii: corners, style: .circular)
        content
            .background(on ? CPColor.surface4 : hovering && enabled ? CPColor.surface3 : CPColor.surface2, in: shape)
            .overlay(shape.strokeBorder(on ? CPColor.lineStrong : CPColor.line, lineWidth: 1))
            .contentShape(shape)
            .onHover { hovering = $0 }
            .animation(CPMotion.hover, value: hovering)
            .animation(CPMotion.hover, value: on)
    }
}

/// One click chooses, a double click also goes on.
@MainActor private func pressed(_ choose: () -> Void, _ next: () -> Void) {
    choose()
    if NSApp.currentEvent?.clickCount == 2 { next() }
}

private struct CreateRow<Content: View>: View {
    let on: Bool
    let height: CGFloat
    let corners: RectangleCornerRadii
    let choose: () -> Void
    let next: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button { pressed(choose, next) } label: {
            HStack(spacing: 12) {
                content()
                Spacer(minLength: 0)
                ChosenTick(on: on)
            }
            .padding(.horizontal, 14).frame(height: height)
            .modifier(ChoiceSurface(on: on, corners: corners))
        }
        .cpPlain(corners: corners, ringInside: true)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A kind of server: what it is, and for Minecraft how fast it runs and whether it takes plugins and mods.
private struct CreateCard: View {
    let choice: CreateFlow.Choice
    let on: Bool
    var cannot: String?
    let corners: RectangleCornerRadii
    let choose: () -> Void
    let next: () -> Void
    @State private var shakes: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Button { pressed(choose, next) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(icon: choice.icon).font(.system(size: 18)).foregroundStyle(CPColor.ink).frame(width: 18, height: 18)
                    Text(choice.name).font(CPFont.text(15, weight: .semibold)).foregroundStyle(CPColor.ink).lineLimit(1)
                    if let tag = choice.tag { CPTag(tag) }
                    Spacer(minLength: 0)
                    ChosenTick(on: on)
                }
                .opacity(cannot == nil ? 1 : 0.4)
                Text(choice.blurb).font(CPFont.text(12)).foregroundStyle(CPColor.inkDim).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true).opacity(cannot == nil ? 1 : 0.4)
                Spacer(minLength: 0)
                if let cannot {
                    Label(cannot, icon: "ban").font(CPFont.text(12)).foregroundStyle(CPColor.inkDim)
                } else if let speed = choice.speed {
                    facts(speed)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .modifier(ChoiceSurface(on: on, corners: corners))
        }
        .cpPlain(corners: corners, ringInside: true)
        .allowsHitTesting(cannot == nil)
        .focusable(cannot == nil)
        .overlay {
            // a press on one that can't run here shakes it: the reason is written on the card
            if cannot != nil, !still {
                Color.clear.contentShape(Rectangle()).onTapGesture { withAnimation(.linear(duration: 0.3)) { shakes += 1 } }
            }
        }
        .modifier(ShakeEffect(shakes: shakes))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { if cannot == nil { choose() } }
    }

    private func facts(_ speed: Int) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Text("Speed").fixedSize()
                HStack(spacing: 2) { ForEach(0..<5) { i in Capsule().fill(i < speed ? CPColor.inkDim : CPColor.surface4).frame(width: 8, height: 4) } }
            }
            Spacer(minLength: 0)
            Label("Plugins", icon: choice.plugins ? "check" : "x").opacity(choice.plugins ? 1 : 0.55)
            Label("Mods", icon: choice.mods ? "check" : "x").opacity(choice.mods ? 1 : 0.55)
        }
        .font(CPFont.text(11, weight: .medium)).foregroundStyle(CPColor.inkDim).labelStyle(CreateFactStyle()).lineLimit(1)
    }

    private var spoken: String {
        var s = [choice.name, choice.tag, choice.blurb].compactMap { $0 }.joined(separator: ". ")
        if let cannot { return s + " " + cannot }
        if let speed = choice.speed { s += " Speed \(speed) of 5. \(choice.plugins ? "Takes" : "No") plugins, \(choice.mods ? "takes" : "no") mods." }
        return s
    }
}

private struct CreateFactStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 4) { configuration.icon; configuration.title } }
}

/// just UI's `TabBar` in its "steps" mode: back, a dot for every step, and on.
struct CreateStepBar: View {
    let count: Int
    let at: Int
    let missing: String?
    let last: Bool
    /// Off where Return already means something else, like in a search.
    var enterGoesOn = true
    let back: () -> Void
    let next: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                Image(icon: "chevron-left").font(.system(size: 18, weight: .medium)).foregroundStyle(CPColor.ink)
                    .frame(width: 46, height: 44).background(CPColor.surface3, in: CPPill)
            }
            .cpTap(hoverScale: 1, radius: 22).iconHelp("Back").disabled(at == 0)
            Spacer(minLength: 0)
            Button(action: next) { Text(last ? "Create server" : "Next").frame(minWidth: 104 - 2 * CPButtonSize.md.hPad) }
                .buttonStyle(CreateNextStyle(primary: last))
                .disabled(missing != nil)
                .keyboardShortcut(enterGoesOn ? .defaultAction : nil)
        }
        .overlay { dots }       // in the middle of the bar, not of what the two buttons leave free
        .padding(8).frame(height: 60)
        .background(CPColor.surface2, in: CPPill)
        .overlay(CPPill.strokeBorder(CPColor.line, lineWidth: 1))
        .animation(CPMotion.hover, value: at)
    }

    private var dots: some View {
        VStack(spacing: 6) {
            HStack(spacing: 7) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule().fill(CPColor.ink).opacity(i == at ? 1 : i < at ? 0.6 : 0.28).frame(width: i == at ? 22 : 7, height: 7)
                }
            }
            Text(missing ?? "Step \(at + 1) of \(count)").font(CPFont.text(11, weight: .medium)).foregroundStyle(CPColor.inkDim).lineLimit(1)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Step \(at + 1) of \(count). \(missing ?? "")")
    }
}

/// Next is just UI's white button, so crimson stays for the one press that makes something.
private struct CreateNextStyle: ButtonStyle {
    let primary: Bool
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, primary: primary) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let primary: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled
        @Environment(\.isFocused) private var focused

        var body: some View {
            configuration.label
                .font(CPFont.text(15, weight: .semibold)).foregroundStyle(primary ? CPColor.onAccent : CPColor.solid)
                .padding(.horizontal, 22).frame(height: 44)
                .background(primary ? (configuration.isPressed ? CPColor.accentPress : hovering ? CPColor.accentHover : CPColor.accent) : CPColor.ink.opacity(hovering ? 0.88 : 1), in: CPPill)
                .cpFocusRing(CPPill, on: focused)
                .contentShape(CPPill)
                .opacity(enabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .onHover { hovering = $0 && enabled }
                .animation(CPMotion.hover, value: hovering).animation(CPMotion.press, value: configuration.isPressed)
        }
    }
}

/// The box to accept Minecraft's licence, with the licence one press away. The link is beside the box and not in it, so
/// opening the licence never ticks it.
struct EulaRow: View {
    @Binding var accepted: Bool

    var body: some View {
        HStack(spacing: 14) {
            Toggle(isOn: $accepted) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(CreateFlow.eula).font(CPFont.text(14, weight: .medium)).foregroundStyle(CPColor.ink)
                    Text(CreateFlow.eulaHint).font(CPFont.text(12)).foregroundStyle(CPColor.inkDim).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.cpCheck)
            Button("Read it", icon: "external-link") { NSWorkspace.shared.open(Eula.url) }.cpButton(size: .sm).help(Eula.url.absoluteString)
        }
        .padding(.leading, 16).padding(.trailing, 14).padding(.vertical, 12)
        .background(CPColor.surface2, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(CPColor.line, lineWidth: 1))
    }
}

/// How far something is, 6 high. Without a number a piece of the bar glides from side to side.
struct CPProgressBar: View {
    let share: Double?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                CPPill.fill(CPColor.surface4)
                if let share {
                    CPPill.fill(CPColor.ink).frame(width: max(6, g.size.width * min(1, max(0, share)))).animation(CPMotion.hover, value: share)
                } else {
                    TimelineView(.animation(minimumInterval: 1 / 30)) { t in
                        let turn = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
                        let way = (1 - cos(turn * 2 * .pi)) / 2
                        CPPill.fill(CPColor.ink).frame(width: g.size.width * (still ? 1 : 0.3))
                            .offset(x: still ? 0 : g.size.width * 0.7 * way).opacity(still ? 0.3 + 0.5 * way : 1)
                    }
                }
            }
        }
        .frame(height: 6)
        .accessibilityElement().accessibilityLabel("Progress").accessibilityValue(share.map { "\(Int($0 * 100))%" } ?? "Working")
    }
}

/// just UI's `Tag`: one word beside a name.
struct CPTag: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(CPFont.text(11, weight: .semibold)).foregroundStyle(CPColor.inkDim).lineLimit(1).fixedSize()
            .padding(.horizontal, 7).padding(.vertical, 1)
            .background(CPColor.surface2, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(CPColor.line, lineWidth: 1))
    }
}

// MARK: - The questions

/// Both questions in one window: a second one opened while the first closes could get lost.
private struct CreateQuestionView: View {
    let model: CreateModel

    var body: some View {
        switch model.question {
        case .memory(let warnings):
            CPDialog(icon: "alert", tone: .warn, title: "This Mac might struggle with this server", message: warnings.map(\.message).joined(separator: "\n\n"),
                     buttons: [.init(title: "Go back") { model.answer(false) }, .init(title: "Create anyway", variant: .primary) { model.answer(true) }], cancel: 0, first: 1).id(1)
        case .download: DownloadQuestionView(java: CreateFlow.needsJava(model.choice), answer: model.answer).id(2)
        case nil: EmptyView()
        }
    }
}

struct DownloadQuestionView: View {
    let java: Bool
    let answer: (Bool) -> Void

    var body: some View {
        CPDialog(icon: "download", fromApp: true, title: CreatePermission.title, message: CreatePermission.message(java: java),
                 buttons: [.init(title: "Don’t allow") { answer(false) }, .init(title: "Allow", variant: .primary) { answer(true) }], cancel: 0, first: 0)
    }
}
