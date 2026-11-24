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
    }

    public func matches(_ openTab: OpenTab) -> Bool {
        browser == openTab.browser
            && originalWindowIndex == openTab.windowIndex
            && url == openTab.url
    }
}
