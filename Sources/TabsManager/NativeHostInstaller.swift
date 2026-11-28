import Foundation
import TabsManagerCore

/// Tells each browser where the bridge helper is, and keeps a copy of the Chromium
/// extension in a fixed folder for "Load unpacked". Browsers look for
/// `NativeMessagingHosts/com.tabsmanager.bridge.json` under Application Support; the file
/// names the helper and the only extension allowed to start it.
enum NativeHostInstaller {
    static var helperURL: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Helpers/TabsManagerBridge")
    }

    /// The Mozilla-signed Firefox and Zen extension, when the build includes one.
    static var signedGeckoExtensionURL: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Resources/Extensions/TabsManagerBridge.xpi")
    }

    static var bundledChromiumExtensionURL: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Resources/Extensions/Chromium")
    }

    /// Chromium browsers load the unpacked extension from here. It stays put when the app
    /// is replaced, and Finder's Go to Folder reaches it (unlike a folder inside the app).
    static func chromiumExtensionURL(supportDirectory: URL = .applicationSupportDirectory) -> URL {
        supportDirectory.appending(path: "TabsManager/Browser Extension")
    }

    /// Runs on every launch when the helper exists (not under `swift run`): cheap, and it
    /// repairs paths if the app was moved or the extension changed.
    static func install(supportDirectory: URL = .applicationSupportDirectory) {
        let helper = helperURL.path(percentEncoded: false)
        guard FileManager.default.isExecutableFile(atPath: helper) else { return }
        for browser in BrowserID.allCases {
            guard let family = browser.extensionFamily,
                  let data = manifest(helperPath: helper, family: family) else { continue }
            for folder in browser.nativeMessagingFolders {
                let base = supportDirectory.appending(path: folder)
                // A Chromium browser's folder exists once it has run; don't create folders for
                // browsers that are not installed. Firefox's "Mozilla" folder may not exist yet.
                guard family == .gecko || FileManager.default.fileExists(atPath: base.path(percentEncoded: false)) else {
                    continue
                }
                write(data, to: base.appending(path: "NativeMessagingHosts/\(ExtensionBridge.hostName).json"))
            }
        }
        syncChromiumExtension(to: chromiumExtensionURL(supportDirectory: supportDirectory))
    }

    static func manifest(helperPath: String, family: BrowserID.ExtensionFamily) -> Data? {
        var manifest: [String: Any] = [
            "name": ExtensionBridge.hostName,
            "description": "TabsManager bridge",
            "path": helperPath,
            "type": "stdio",
        ]
        switch family {
        case .gecko: manifest["allowed_extensions"] = [ExtensionBridge.geckoExtensionID]
        case .chromium: manifest["allowed_origins"] = ["chrome-extension://\(ExtensionBridge.chromiumExtensionID)/"]
        }
        return try? JSONSerialization.data(
            withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
    }

    private static func write(_ data: Data, to file: URL) {
        guard (try? Data(contentsOf: file)) != data else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    /// Copies each bundled file that differs. Browsers read the folder when they start.
    private static func syncChromiumExtension(to destination: URL) {
        let source = bundledChromiumExtensionURL
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: source.path(percentEncoded: false)) else {
            return
        }
        try? FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        for name in files {
            guard let data = try? Data(contentsOf: source.appending(path: name)) else { continue }
            write(data, to: destination.appending(path: name))
        }
    }
}
