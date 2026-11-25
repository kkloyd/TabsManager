import Foundation

public struct OpenTab: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let browser: BrowserID
    public let windowIndex: Int
    public let tabIndex: Int
    public let title: String
    public let url: URL
    public let isActive: Bool
    public let browserWindowID: String?
    public let browserTabID: String?

    public init(
        id: UUID = UUID(),
        browser: BrowserID,
        windowIndex: Int,
        tabIndex: Int,
        title: String,
        url: URL,
        isActive: Bool,
        browserWindowID: String? = nil,
        browserTabID: String? = nil
    ) {
        self.id = id
        self.browser = browser
        self.windowIndex = windowIndex
        self.tabIndex = tabIndex
        self.title = title
        self.url = url
        self.isActive = isActive
        self.browserWindowID = browserWindowID
        self.browserTabID = browserTabID
    }
}
