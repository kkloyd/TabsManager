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

    /// Gecko browsers have no AppleScript for tabs; they talk to the app through the
    /// TabsManager extension instead (see `ExtensionBridge`).
    public var usesExtensionBridge: Bool {
        self == .firefox || self == .zen
    }

    public var supportsAppleScriptTabReading: Bool {
        !usesExtensionBridge
    }
}
