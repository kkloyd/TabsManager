import Foundation

public enum BrowserID: String, CaseIterable, Codable, Identifiable, Sendable {
    case safari
    case chrome
    case chromium
    case helium
    case edge
    case brave
    case vivaldi
    case opera
    case firefox
    case zen

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .safari: "Safari"
        case .chrome: "Google Chrome"
        case .chromium: "Chromium"
        case .helium: "Helium"
        case .edge: "Microsoft Edge"
        case .brave: "Brave Browser"
        case .vivaldi: "Vivaldi"
        case .opera: "Opera"
        case .firefox: "Firefox"
        case .zen: "Zen"
        }
    }

    /// The standard bundle identifier. Use `bundleIdentifiers` to recognize a browser:
    /// some builds ship under another one.
    public var bundleIdentifier: String { bundleIdentifiers[0] }

    /// Every bundle identifier this browser is known under, the standard one first.
    public var bundleIdentifiers: [String] {
        switch self {
        case .chromium: ["org.chromium.Chromium", "io.ungoogled-software.ungoogled-chromium"]
        default: [primaryBundleIdentifier]
        }
    }

    public static func matching(bundleIdentifier: String) -> BrowserID? {
        allCases.first { $0.bundleIdentifiers.contains(bundleIdentifier) }
    }

    private var primaryBundleIdentifier: String {
        switch self {
        case .safari: "com.apple.Safari"
        case .chrome: "com.google.Chrome"
        case .chromium: "org.chromium.Chromium"
        case .helium: "net.imput.helium"
        case .edge: "com.microsoft.edgemac"
        case .brave: "com.brave.Browser"
        case .vivaldi: "com.vivaldi.Vivaldi"
        case .opera: "com.operasoftware.Opera"
        case .firefox: "org.mozilla.firefox"
        case .zen: "app.zen-browser.zen"
        }
    }

    /// Which build of the TabsManager Bridge extension the browser runs; nil for Safari,
    /// which is driven through AppleScript.
    public enum ExtensionFamily: Sendable {
        case gecko
        case chromium
    }

    public var extensionFamily: ExtensionFamily? {
        switch self {
        case .safari: nil
        case .firefox, .zen: .gecko
        default: .chromium
        }
    }

    /// Every browser but Safari talks to the app through the extension (see `ExtensionBridge`).
    public var usesExtensionBridge: Bool { extensionFamily != nil }

    /// Folders under Application Support with the browser's `NativeMessagingHosts` folder.
    /// Zen reads Mozilla's folder; its own one is written too in case a later Zen moves it.
    /// Opera and Vivaldi get Chrome's folder too: some of their builds read it instead.
    public var nativeMessagingFolders: [String] {
        switch self {
        case .safari: []
        case .firefox: ["Mozilla"]
        case .zen: ["Mozilla", "zen"]
        case .chrome: ["Google/Chrome"]
        case .chromium: ["Chromium"]
        case .helium: ["net.imput.helium"]
        case .edge: ["Microsoft Edge"]
        case .brave: ["BraveSoftware/Brave-Browser"]
        case .vivaldi: ["Vivaldi", "Google/Chrome"]
        case .opera: ["com.operasoftware.Opera", "Google/Chrome"]
        }
    }

    /// The page that lists extensions, for loading the unpacked Chromium extension.
    public var extensionsPageURL: URL? {
        switch self {
        case .safari, .firefox, .zen: nil
        case .edge: URL(string: "edge://extensions")
        case .brave: URL(string: "brave://extensions")
        case .vivaldi: URL(string: "vivaldi://extensions")
        case .opera: URL(string: "opera://extensions")
        default: URL(string: "chrome://extensions")
        }
    }
}
