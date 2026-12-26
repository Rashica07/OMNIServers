import SwiftUI

/// Port of `ChangeVersionModal.tsx`: swap a stopped server's jar/loader in
/// place. Always takes a safety backup first (verified, like
/// `change_server_version`); world, mods and configs are untouched.
struct ChangeVersionSheet: View {
    @Bindable var server: ServerRecord
    @Environment(\.dismiss) private var dismiss
    @State private var loader: Loader = .paper
    @State private var versions: [VersionInfo] = []
    @State private var version: String?
    @State private var loading = false
    @State private var working = false
    @State private var progress: String?
    @State private var error: String?

    private let loaders: [Loader] = [.vanilla, .paper, .fabric]
    /// Where the versions come from. Tests give their own, so a picture asks nobody on the internet.
    static var listVersions: (Loader) async throws -> [VersionInfo] = { try await Provisioner.listVersions($0) }

    var body: some View {
        CPWindow(title: WindowWords.changeTitle, line: WindowWords.changeLine, error: error,
                 verb: WindowWords.changeVerb, busy: working, ready: version != nil && !loading, action: { Task { await run() } }) {
            CPSegmentedPicker(selection: $loader, labels: loaders.map { ($0, $0.label) })
                .disabled(working)
            CPField(label: "Minecraft version") {
                if loading {
                    CPSkeleton(rows: 1)
                } else {
                    CPSelect(label: "Minecraft version", selection: $version,
                             options: versions.filter { $0.kind == "release" }.prefix(60).map { (Optional($0.id), $0.id) })
                        .disabled(working)
                }
            }
            if let v = version, let mc = server.mcVersion, compare(v, mc) < 0 {
                CPBanner(tone: .warn, message: "Going back from \(mc) to \(v) can corrupt a world that was already opened in the newer version. Keep the backup.")
            }
            if let progress, working { Text(progress).font(CPFont.tiny()).foregroundStyle(CPColor.inkFaint) }
        }
        .task(id: loader) { await load() }
        .onAppear {
            if let l = Loader(rawValue: server.serverType.rawValue), loaders.contains(l) { loader = l }
        }
    }

    private func load() async {
        loading = true; error = nil
        defer { loading = false }
        do {
            versions = try await ChangeVersionSheet.listVersions(loader)
            version = versions.first(where: { $0.id == server.mcVersion })?.id ?? versions.first(where: { $0.kind == "release" })?.id
        } catch { self.error = error.localizedDescription }
    }

    private func run() async {
        guard let version else { return }
        working = true; error = nil
        defer { working = false }
        let dir = URL(fileURLWithPath: server.path)
        do {
            progress = "Backing up first…"
            try await Task.detached {
                let b = try BackupManager.backupNow(dir: dir, label: "before version/loader change", trigger: "manual") { _ in }
                if try !BackupManager.verifyAndRecord(dir: dir, id: b.id) {
                    throw ProvisionError.message("The safety backup failed verification — stopping before touching anything.")
                }
            }.value
            let created = try await Provisioner.changeVersion(
                dir: dir, oldLaunchTarget: server.launchTarget, name: server.name, ramMB: server.ramMB,
                javaPath: server.javaPath, loader: loader, mcVersion: version, loaderVersion: nil
            ) { p in Task { @MainActor in progress = p.message } }
            server.serverType = created.serverType
            server.launchTarget = created.launchTarget
            server.mcVersion = created.mcVersion
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Numeric dotted-version compare ("1.20.4" < "1.21").
    private func compare(_ a: String, _ b: String) -> Int {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p < q ? -1 : 1 }
        }
        return 0
    }
}
