import Foundation
import Testing
@testable import TabsManager

struct LegacyMigrationTests {
    private func makeDefaults() -> (UserDefaults, String) {
        let suite = "TabsManagerMigrationTests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    @Test
    func movesTheOldFolderAndCopiesSettingsOnce() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let support = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: support) }
        let old = support.appending(path: LegacyMigration.legacyFolderName)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try Data("[]".utf8).write(to: old.appending(path: "archive.json"))
        defaults.set("site", forKey: "openGrouping") // already set under the new name

        LegacyMigration.run(
            defaults: defaults,
            legacySettings: ["openGrouping": "window", "quickSwitcherShortcut": "40:2048"],
            supportDirectory: support
        )

        let moved = support.appending(path: LegacyMigration.folderName).appending(path: "archive.json")
        #expect(FileManager.default.fileExists(atPath: moved.path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: old.path(percentEncoded: false)))
        #expect(defaults.string(forKey: "openGrouping") == "site")
        #expect(defaults.string(forKey: "quickSwitcherShortcut") == "40:2048")

        // A second launch changes nothing, even if old settings reappear.
        LegacyMigration.run(
            defaults: defaults, legacySettings: ["autoRefreshSeconds": 3], supportDirectory: support
        )
        #expect(defaults.object(forKey: "autoRefreshSeconds") == nil)
    }

    @Test
    func keepsAnExistingNewFolder() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let support = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: support) }
        let old = support.appending(path: LegacyMigration.legacyFolderName)
        let new = support.appending(path: LegacyMigration.folderName)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)

        LegacyMigration.run(defaults: defaults, legacySettings: nil, supportDirectory: support)

        #expect(FileManager.default.fileExists(atPath: old.path(percentEncoded: false)))
    }
}
