import Foundation

public enum DuplicateFinder {
    /// URL strings that appear on two or more tabs.
    public static func duplicateURLs(in tabs: [some SearchableTab]) -> Set<String> {
        var seen = Set<String>()
        var duplicates = Set<String>()
        for tab in tabs {
            let url = tab.searchURL.absoluteString
            if !seen.insert(url).inserted { duplicates.insert(url) }
        }
        return duplicates
    }

    /// For each duplicated URL, every copy except one to keep.
    /// Keeps the active tab if any (lowest position among active ones), otherwise the lowest position.
    public static func extraCopies(in tabs: [OpenTab]) -> Set<OpenTab.ID> {
        var extras = Set<OpenTab.ID>()
        for (_, copies) in Dictionary(grouping: tabs, by: { $0.url.absoluteString }) where copies.count > 1 {
            let ordered = copies.sorted {
                ($0.browser.displayName, $0.windowIndex, $0.tabIndex)
                    < ($1.browser.displayName, $1.windowIndex, $1.tabIndex)
            }
            let keeper = ordered.first(where: \.isActive) ?? ordered[0]
            for copy in copies where copy.id != keeper.id { extras.insert(copy.id) }
        }
        return extras
    }
}
