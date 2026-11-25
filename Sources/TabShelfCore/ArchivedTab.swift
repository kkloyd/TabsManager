import Foundation

public struct ArchivedTab: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public let browser: BrowserID
    public let title: String
    public let url: URL
    public let originalWindowIndex: Int
    public let originalTabIndex: Int
    public let wasActive: Bool
    public let archivedAt: Date
    public let youtubeState: YouTubeState?
    public let snapshotID: UUID?
    /// The browser's own IDs at save time. Nil in records saved by older versions.
    public let originalBrowserWindowID: String?
    public let originalBrowserTabID: String?

    public init(
        openTab: OpenTab,
        archivedAt: Date = .now,
        snapshotID: UUID? = nil
    ) {
        id = UUID()
        browser = openTab.browser
        title = openTab.title
        url = openTab.url
        originalWindowIndex = openTab.windowIndex
        originalTabIndex = openTab.tabIndex
        wasActive = openTab.isActive
        self.archivedAt = archivedAt
        youtubeState = YouTubeState(url: openTab.url)
        self.snapshotID = snapshotID
        originalBrowserWindowID = openTab.browserWindowID
        originalBrowserTabID = openTab.browserTabID
    }

    /// Whether saving `openTab` should replace this record.
    ///
    /// Browser and URL must always agree (browsers can reuse IDs after a restart).
    /// Then the most specific identity both sides have decides: tab ID, else window ID,
    /// else window position (records saved before IDs were stored).
    public func matches(_ openTab: OpenTab) -> Bool {
        guard browser == openTab.browser, url == openTab.url else { return false }
        if let savedTabID = originalBrowserTabID, let tabID = openTab.browserTabID {
            return savedTabID == tabID
        }
        if let savedWindowID = originalBrowserWindowID, let windowID = openTab.browserWindowID {
            return savedWindowID == windowID
        }
        return originalWindowIndex == openTab.windowIndex
    }
}
