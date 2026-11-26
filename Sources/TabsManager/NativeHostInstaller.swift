import Foundation
import TabsManagerCore

/// Tells Firefox and Zen where the bridge helper is. Each looks for
/// `NativeMessagingHosts/com.tabsmanager.bridge.json` in its folder under Application
/// Support; the file names the helper and the only extension allowed to start it.
enum NativeHostInstaller {
    /// Firefox reads the Mozilla folder. Zen is a Firefox fork; it is not documented
    /// which folder it reads, so the file goes into both.
    static let browserFolders = ["Mozilla", "zen"]

    static var helperURL: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Helpers/TabsManagerBridge")
    }

    static var extensionURL: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Resources/FirefoxExtension")
    }

    /// Writes the files when the helper exists (not under `swift run`). Cheap enough for
    /// every launch, and it repairs the path if the app was moved.
    static func install(supportDirectory: URL = .applicationSupportDirectory) {
        let helper = helperURL
        guard FileManager.default.isExecutableFile(atPath: helper.path(percentEncoded: false)) else { return }
        let manifest: [String: Any] = [
            "name": ExtensionBridge.hostName,
            "description": "TabsManager bridge",
            "path": helper.path(percentEncoded: false),
            "type": "stdio",
            "allowed_extensions": [ExtensionBridge.extensionID],
        ]
        guard let data = try? JSONSerialization.data(
            withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        ) else { return }
        for folder in browserFolders {
            let directory = supportDirectory.appending(path: "\(folder)/NativeMessagingHosts")
            let file = directory.appending(path: "\(ExtensionBridge.hostName).json")
            guard (try? Data(contentsOf: file)) != data else { continue }
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
    }
}
