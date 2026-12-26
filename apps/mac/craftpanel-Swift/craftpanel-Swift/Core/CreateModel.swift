import Foundation
import Observation

/// What is chosen and typed in the "New server" window, and what happens when Next and Create are pressed. The window only
/// draws this. `CreateWizardViewModel.cs` in the Windows/Linux app does the same things in the same order.
@MainActor @Observable
final class CreateModel {
    /// How the window was opened: "New server", "Quick start" or "Browse modpacks".
    enum Start: String, Identifiable { case own, gameMode, modpack; var id: String { rawValue } }
    enum Question { case memory([RamAdvisor.Warning]), download }

    // MARK: What the window needs from outside, replaced in tests

    struct Outside {
        var versions: (Loader) async throws -> [VersionInfo] = { try await Provisioner.listVersions($0) }
        var packs: (String) async throws -> [Modpacks.Hit] = { try await Modpacks.search($0) }
        var make: @MainActor (CreateOrder, @escaping (ProvisionProgress) -> Void) async throws -> ServerRecord = { try await ServerMaker.make($0, progress: $1) }
        var permission: CreatePermission = .shared
        var memory: () -> SystemMemory = { .current() }
        var folder: URL = CreateFlow.serversFolder
    }
    @ObservationIgnored private let outside: Outside

    // MARK: Chosen and typed

    private(set) var step = CreateFlow.Step.type
    private(set) var choice = "paper"
    private(set) var mode = CreateFlow.gameModes[0]
    private(set) var version: String?
    private(set) var pack: Modpacks.Hit?
    /// nil until somebody types a name: then it follows the choice.
    var typedName: String?
    var parent: URL
    var ramMB = Double(AppDefaults.defaultRAMMB)
    /// The slider follows the recommendation until somebody moves it.
    var followsMemory = true
    var players = 4
    var javaPath = AppDefaults.defaultJavaPath
    var world = CreateOrder.World()
    /// Never ticked by the app, and forgotten with the window.
    var eula = false

    // MARK: Lists

    private(set) var versions: [VersionInfo] = []
    private(set) var loadingVersions = false
    private(set) var versionsError: String?
    var versionQuery = "" { didSet { keepChosenVisible() } }
    var unstable = false { didSet { keepChosenVisible() } }
    @ObservationIgnored private var versionsOf: String?

    private(set) var packs: [Modpacks.Hit] = []
    private(set) var loadingPacks = false
    private(set) var packsError: String?
    var packQuery = ""
    @ObservationIgnored private var packSearch = 0

    // MARK: Making

    var question: Question?
    private(set) var refused = false
    private(set) var error: String?
    private(set) var progress = ProvisionProgress(stage: "", message: "", pct: nil)

    // MARK: From the app, set by the window

    var hasServers = false
    var takenPorts: Set<UInt16> = []
    /// Memory that running servers already take.
    var othersMB = 0
    @ObservationIgnored var done: (ServerRecord) -> Void = { _ in }

    init(_ start: Start = .own, outside given: Outside? = nil) {
        let outside = given ?? Outside()
        self.outside = outside
        parent = outside.folder
        switch start {
        case .own: break
        case .gameMode: choice = "gamemode"; step = .mode
        case .modpack: choice = "modpack"; step = .pack
        }
    }

    // MARK: Read by the window

    var steps: [CreateFlow.Step] { CreateFlow.steps(choice) }
    /// 0 for the first step.
    var place: Int { steps.firstIndex(of: step) ?? steps.count - 1 }
    var last: Bool { step == .setup }
    var name: String {
        get { typedName ?? CreateFlow.name(choice, mode: mode, pack: pack?.title) }
        set { typedName = newValue }
    }
    var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    var dir: URL { CreateFlow.folder(trimmedName, in: parent) }
    var title: String { CreateFlow.title(step, id: choice, mode: mode, name: trimmedName) }
    var missing: String? {
        CreateFlow.missing(step, picked: step == .pack ? pack != nil : version != nil, loading: step == .pack ? loadingPacks : loadingVersions,
                           name: name, eula: eula, id: choice)
    }
    var ramKind: RamAdvisor.Kind {
        switch choice {
        case "omnihost", "bedrock": .bedrock
        case "modpack": .modpack
        case "forge", "neoforge": .modded
        case "gamemode" where mode.minigame: .minigame
        default: .vanillaLike
        }
    }
    var shownVersions: [VersionInfo] {
        let q = versionQuery.trimmingCharacters(in: .whitespaces)
        return versions.filter { (unstable || $0.kind == "release") && (q.isEmpty || $0.id.localizedCaseInsensitiveContains(q)) }
    }

    // MARK: Choosing

    func choose(_ id: String) {
        guard CreateFlow.cannot(id, mac: true) == nil else { return }
        choice = id
    }
    func choose(_ m: CreateFlow.GameMode) { mode = m }
    func choose(version id: String) { version = id }
    func choose(_ p: Modpacks.Hit) { pack = p }

    /// What is chosen is always something you can see, so Next never takes a version the search has hidden.
    private func keepChosenVisible() {
        let shown = shownVersions
        if !shown.contains(where: { $0.id == version }) { version = (shown.first { $0.kind == "release" } ?? shown.first)?.id }
    }

    // MARK: Going on and back

    func next() {
        guard missing == nil, step != .working else { return }
        if last { create(); return }
        go(steps[place + 1])
    }

    func back() {
        guard step != .working, place > 0 else { return }
        go(steps[place - 1])
    }

    private func go(_ s: CreateFlow.Step) {
        step = s
        error = nil; refused = false
        if s == .version { Task { await loadVersions() } }
        if s == .pack { Task { await searchPacks() } }
    }

    /// When the window opens in the middle of the steps.
    func appeared() { if step == .pack, packs.isEmpty { Task { await searchPacks() } } }

    func loadVersions(again: Bool = false) async {
        guard let loader = Loader(rawValue: choice), again || versionsOf != choice else { return }
        versionsOf = choice; versions = []; version = nil; versionsError = nil; versionQuery = ""; loadingVersions = true
        do {
            let list = try await outside.versions(loader)
            guard versionsOf == loader.rawValue else { return }      // another type was picked meanwhile: this answer is late
            versions = list
            keepChosenVisible()
        } catch {
            guard versionsOf == loader.rawValue else { return }
            versionsError = error.localizedDescription; versionsOf = nil
        }
        loadingVersions = false
    }

    func searchPacks() async {
        packSearch += 1
        let mine = packSearch
        loadingPacks = true; packsError = nil
        do {
            let found = try await outside.packs(packQuery.trimmingCharacters(in: .whitespaces))
            guard mine == packSearch else { return }
            packs = found
            if !found.contains(where: { $0.id == pack?.id }) { pack = nil }
        } catch {
            guard mine == packSearch else { return }
            packs = []; pack = nil; packsError = error.localizedDescription
        }
        loadingPacks = false
    }

    // MARK: Create

    private func create() {
        error = nil; refused = false
        let warnings = CreateFlow.needsJava(choice)
            ? RamAdvisor.warnings(chosenMB: Int(ramMB), kind: ramKind, players: players, system: outside.memory(), otherAllocatedMB: othersMB) : []
        if warnings.isEmpty { askDownload() } else { question = .memory(warnings) }
    }

    private func askDownload() {
        if outside.permission.mustAsk(hasServers: hasServers) { question = .download } else { question = nil; Task { await make() } }
    }

    func answer(_ yes: Bool) {
        switch question {
        case .memory: if yes { askDownload() } else { question = nil }
        case .download:
            question = nil
            if yes { outside.permission.allow(); Task { await make() } } else { refused = true }
        case nil: break
        }
    }

    func make() async {
        guard step == .setup, missing == nil else { return }
        let order = CreateOrder(choice: choice, version: version, mode: mode, packID: pack?.projectID, name: trimmedName, dir: dir, ramMB: UInt32(ramMB),
                                javaPath: javaPath, world: world, takenPorts: takenPorts, eulaAccepted: eula)
        progress = ProvisionProgress(stage: "", message: "Getting ready…", pct: nil)
        step = .working
        do {
            done(try await outside.make(order) { p in Task { @MainActor in self.progress = p } })
        } catch {
            self.error = error.localizedDescription
            step = .setup
        }
    }
}

/// "Create my server" on the empty Overview: the newest Minecraft with one press, once the EULA is accepted.
@MainActor @Observable
final class QuickCreate {
    /// Never ticked by the app.
    var eula = false
    var asking = false
    private(set) var busy: Bool
    private(set) var message: String
    private(set) var error: String?
    private(set) var refused = false
    @ObservationIgnored private let permission: CreatePermission
    @ObservationIgnored private let make: @MainActor (_ existing: [ServerRecord], _ eulaAccepted: Bool, _ progress: @escaping (ProvisionProgress) -> Void) async throws -> ServerRecord
    @ObservationIgnored var existing: [ServerRecord] = []
    @ObservationIgnored var done: (ServerRecord) -> Void = { _ in }

    /// `message` and `error` are for pictures: the card while it works, or after it failed.
    init(message: String? = nil, error: String? = nil, permission: CreatePermission? = nil,
         make: @escaping @MainActor ([ServerRecord], Bool, @escaping (ProvisionProgress) -> Void) async throws -> ServerRecord = {
             try await QuickServer.create(existing: $0, baseDir: CreateFlow.serversFolder, eulaAccepted: $1, progress: $2)
         }) {
        busy = message != nil; self.message = message ?? ""; self.error = error
        self.permission = permission ?? .shared; self.make = make
    }

    func press() async {
        guard eula, !busy else { return }
        error = nil; refused = false
        if permission.mustAsk(hasServers: !existing.isEmpty) { asking = true } else { await run() }
    }

    func answer(_ yes: Bool) async {
        asking = false
        if yes { permission.allow(); await run() } else { refused = true }
    }

    private func run() async {
        busy = true; message = "Getting ready…"
        defer { busy = false }
        do { done(try await make(existing, eula) { p in Task { @MainActor in self.message = p.line } }) } catch { self.error = error.localizedDescription }
    }
}
