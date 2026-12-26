import Foundation

/// Minecraft's licence. Only the person at the computer can accept it, so everything that builds a server from Mojang's
/// files takes their answer as a value it can't do without (docs/design.md, section 9). `Eula.cs` in the Windows/Linux app
/// is the same.
nonisolated enum Eula {
    static let url = URL(string: "https://www.minecraft.net/eula")!

    /// The first line of everything that builds a server: before a folder is made or a byte is downloaded.
    static func check(_ accepted: Bool) throws {
        guard accepted else { throw ProvisionError.message("Accept Minecraft's EULA first. Nothing was created.") }
    }

    /// The only place that writes the yes. Other lines of an existing file stay as they are.
    static func write(in dir: URL) throws {
        let file = dir.appending(path: "eula.txt")
        let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        let new: String
        if old.isEmpty {
            new = "# Accepted in OMNIServers: \(url.absoluteString)\neula=true\n"
        } else if old.contains("eula=") {
            new = old.split(separator: "\n", omittingEmptySubsequences: false).map { $0.hasPrefix("eula=") ? "eula=true" : String($0) }.joined(separator: "\n")
        } else {
            new = old + "\neula=true\n"
        }
        try new.write(to: file, atomically: true, encoding: .utf8)
    }
}
