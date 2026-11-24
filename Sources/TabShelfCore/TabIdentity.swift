import Foundation

public enum TabIdentity {
    /// Safari has no tab ID. Match only unique URLs within a stable window.
    public static func preservingIDs(in refreshed: [OpenTab], from previous: [OpenTab]) -> [OpenTab] {
        let previousGroups = Dictionary(grouping: previous, by: key)
        let refreshedGroups = Dictionary(grouping: refreshed, by: key)
        return refreshed.map { tab in
            let identity = key(tab)
            guard let identity,
                  let oldTabs = previousGroups[identity], oldTabs.count == 1,
                  refreshedGroups[identity]?.count == 1,
                  let oldTab = oldTabs.first else { return tab }
            return OpenTab(
                id: oldTab.id, browser: tab.browser,
                windowIndex: tab.windowIndex, tabIndex: tab.tabIndex,
                title: tab.title, url: tab.url, isActive: tab.isActive,
                browserWindowID: tab.browserWindowID, browserTabID: tab.browserTabID
            )
        }
    }

    private static func key(_ tab: OpenTab) -> [String]? {
        if tab.browser != .safari, let tabID = tab.browserTabID, !tabID.isEmpty {
            return [tab.browser.rawValue, "tab", tabID]
        }
        if tab.browser == .safari, let windowID = tab.browserWindowID, !windowID.isEmpty {
            return [tab.browser.rawValue, "window-url", windowID, tab.url.absoluteString]
        }
        return nil
    }
}
