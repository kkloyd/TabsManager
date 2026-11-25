import Foundation
import TabsManagerCore

enum QuickSwitcherMode: Equatable {
    case open
    case shelf
}

struct QuickSwitcherItem: Identifiable, Equatable {
    let id: UUID
    let browser: BrowserID
    let title: String
    let url: URL
    let isActive: Bool

    var displayTitle: String { title.isEmpty ? url.absoluteString : title }
    var site: String { SiteKey.host(for: url) }
}

/// Pure result building, so ranking and ordering can be tested without a window.
enum QuickSwitcherResults {
    static let limit = 50

    /// No query: the visible tab of each window first, then window order.
    static func open(
        _ tabs: [OpenTab], query: String,
        entries: [OpenTab.ID: TabSearchIndexEntry], duplicateURLs: Set<String>
    ) -> [QuickSwitcherItem] {
        let parsed = TabSearchQuery(query)
        let ordered = parsed.isEmpty
            ? tabs.filter(\.isActive) + tabs.filter { !$0.isActive }
            : TabSearch.rank(tabs, entries: entries, query: parsed, duplicateURLs: duplicateURLs)
        return ordered.prefix(limit).map {
            QuickSwitcherItem(id: $0.id, browser: $0.browser, title: $0.title, url: $0.url, isActive: $0.isActive)
        }
    }

    /// No query: most recently saved first.
    static func shelf(
        _ tabs: [ArchivedTab], query: String,
        entries: [ArchivedTab.ID: TabSearchIndexEntry], duplicateURLs: Set<String>
    ) -> [QuickSwitcherItem] {
        let parsed = TabSearchQuery(query)
        let ordered = parsed.isEmpty
            ? tabs.sorted { $0.archivedAt > $1.archivedAt }
            : TabSearch.rank(tabs, entries: entries, query: parsed, duplicateURLs: duplicateURLs)
        return ordered.prefix(limit).map {
            QuickSwitcherItem(id: $0.id, browser: $0.browser, title: $0.title, url: $0.url, isActive: false)
        }
    }

    /// Keeps the highlighted item across a data refresh; otherwise the first result.
    static func selection(keeping previous: UUID?, in items: [QuickSwitcherItem]) -> UUID? {
        if let previous, items.contains(where: { $0.id == previous }) { return previous }
        return items.first?.id
    }
}
