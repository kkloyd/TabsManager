import Foundation

public struct BrowserDescriptor: Identifiable, Hashable, Sendable {
    public let browser: BrowserID

    public var id: BrowserID { browser }
    public var appName: String { browser.displayName }
    public var bundleIdentifier: String { browser.bundleIdentifier }

    public init(browser: BrowserID) {
        self.browser = browser
    }
}
