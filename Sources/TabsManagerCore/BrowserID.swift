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

    public var bundleIdentifier: String {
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
