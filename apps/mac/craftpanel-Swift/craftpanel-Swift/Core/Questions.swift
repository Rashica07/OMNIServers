import Foundation

/// What is asked before something is restored, removed or deleted. The same words as the Windows/Linux app's, which the
/// tests compare.
struct Question: Equatable {
    let title: String
    let message: String
    let verb: String
    var icon = "trash"

    private static let moved = "It's moved to a trash folder inside the server folder, not permanently deleted."

    static let restoreBackup = Question(title: "Restore this backup?",
        message: "The server's current files are backed up first and moved aside, then this backup is extracted over them. If anything goes wrong, everything is put back.",
        verb: "Restore", icon: "history")
    static let deleteBackup = Question(title: "Delete this backup?", message: "This can't be undone.", verb: "Delete")
    static func restoreSnapshot(wholeServer: Bool) -> Question {
        Question(title: "Go back to this snapshot?",
                 message: wholeServer
                    ? "This older snapshot holds the whole server. The server's current files are backed up first and moved aside, then the snapshot is copied over them. If anything goes wrong, everything is put back."
                    : "Only the world goes back. The current world is moved aside (not deleted) and this snapshot is copied in; your mods, plugins and settings stay as they are. If anything goes wrong, the current world is put back.",
                 verb: "Restore", icon: "history")
    }
    static let deleteSnapshot = Question(title: "Delete this snapshot?", message: "Other snapshots aren't affected. This can't be undone.", verb: "Delete")
    static func deleteWorld(_ name: String) -> Question {
        Question(title: "Delete “\(name)”?", message: "The world folder is moved to a trash folder inside the server folder, not permanently deleted.", verb: "Move to trash")
    }
    static func deleteFile(_ name: String) -> Question { Question(title: "Remove \(name)?", message: moved, verb: "Move to trash") }
    static func removeMod(_ name: String) -> Question { Question(title: "Remove \(name)?", message: moved, verb: "Remove") }
    static func removeAddon(_ title: String) -> Question {
        Question(title: "Remove \(title)?", message: "The file is moved to a trash folder inside the server folder.", verb: "Remove")
    }
    static let removeCrossplay = Question(title: "Remove cross-play?",
        message: "Geyser and Floodgate are moved to the server's trash folder. Bedrock players won't be able to join.", verb: "Remove")
}
