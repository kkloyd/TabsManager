import Foundation

/// The app was called TabShelf (bundle ID com.codex.tabshelf) up to build 32. On the first
/// launch under the new name, this moves its data folder and copies its settings, so the
/// archive, hotkey and preferences carry over. It must run before anything reads either.
enum LegacyMigration {
    static let legacyBundleID = "com.codex.tabshelf"
    static let legacyFolderName = "TabShelf"
    static let folderName = "TabsManager"
    private static let doneKey = "migratedFromTabShelf"

    static func run(
        defaults: UserDefaults = .standard,
        legacySettings: [String: Any]? = UserDefaults.standard.persistentDomain(forName: legacyBundleID),
        supportDirectory: URL = .applicationSupportDirectory
    ) {
        guard !defaults.bool(forKey: doneKey) else { return }
        moveDataFolder(in: supportDirectory)
        // Settings already made under the new name win over the old ones.
        for (key, value) in legacySettings ?? [:] where defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
        }
        defaults.set(true, forKey: doneKey)
    }

    /// Moves the old folder only when the new one does not exist yet, so nothing is overwritten.
    private static func moveDataFolder(in supportDirectory: URL) {
        let manager = FileManager.default
        let old = supportDirectory.appending(path: legacyFolderName, directoryHint: .isDirectory)
        let new = supportDirectory.appending(path: folderName, directoryHint: .isDirectory)
        guard manager.fileExists(atPath: old.path(percentEncoded: false)),
              !manager.fileExists(atPath: new.path(percentEncoded: false))
        else { return }
        try? manager.moveItem(at: old, to: new)
    }
}
