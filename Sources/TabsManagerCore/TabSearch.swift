import Foundation

public protocol SearchableTab {
    var searchTitle: String { get }
    var searchURL: URL { get }
    var searchBrowser: BrowserID { get }
    var searchWindowIndex: Int { get }
    var searchIsActive: Bool { get }
}

extension OpenTab: SearchableTab {
    public var searchTitle: String { title }
    public var searchURL: URL { url }
    public var searchBrowser: BrowserID { browser }
    public var searchWindowIndex: Int { windowIndex }
    public var searchIsActive: Bool { isActive }
}

extension ArchivedTab: SearchableTab {
    public var searchTitle: String { title }
    public var searchURL: URL { url }
    public var searchBrowser: BrowserID { browser }
    public var searchWindowIndex: Int { originalWindowIndex }
    public var searchIsActive: Bool { wasActive }
}

/// A parsed search string.
///
/// - Plain words must all match (AND). `"quoted phrase"` is one word. A leading `-` excludes.
/// - A standalone `|` separates alternatives: `claude | codex agent` matches tabs with "claude"
///   or with both "codex" and "agent". Filters and exclusions apply to every alternative.
/// - Filters: `b:`/`browser:`, `d:`/`site:`, `w:`/`window:`, `is:active`, `is:dup`, `is:yt`.
/// - Repeating the same filter key matches either value (`w:1 w:2`); different keys must all pass.
/// - Any other `key:value` token (e.g. `https://…`) is treated as plain text.
public struct TabSearchQuery: Equatable, Sendable {
    /// Word groups; a tab must contain every word of at least one group.
    public private(set) var includeGroups: [[String]] = [[]]
    /// All words of all groups (for ranking).
    public var includes: [String] { includeGroups.flatMap { $0 } }
    public private(set) var excludes: [String] = []
    public private(set) var browsers: [String] = []
    public private(set) var sites: [String] = []
    public private(set) var windows: [Int] = []
    public private(set) var requiresActive = false
    public private(set) var requiresDuplicate = false
    public private(set) var requiresYouTube = false

    public var isEmpty: Bool {
        includes.isEmpty && excludes.isEmpty && browsers.isEmpty && sites.isEmpty
            && windows.isEmpty && !requiresActive && !requiresDuplicate && !requiresYouTube
    }

    public init(_ raw: String = "") {
        for token in Self.tokenize(raw) {
            if token.text == "|" && !token.startsQuoted {
                if includeGroups.last?.isEmpty == false { includeGroups.append([]) }
                continue
            }
            parse(token)
        }
        if includeGroups.count > 1, includeGroups.last?.isEmpty == true { includeGroups.removeLast() }
    }

    private struct Token {
        var text: String
        var startsQuoted: Bool
    }

    private static func tokenize(_ raw: String) -> [Token] {
        var tokens: [Token] = []
        var current = ""
        var inQuote = false
        var startsQuoted = false

        func flush() {
            if !current.isEmpty {
                tokens.append(Token(text: current, startsQuoted: startsQuoted))
            }
            current = ""
            startsQuoted = false
        }

        for character in raw {
            if character == "\"" {
                if current.isEmpty && !inQuote { startsQuoted = true }
                inQuote.toggle()
            } else if character.isWhitespace && !inQuote {
                flush()
            } else {
                current.append(character)
            }
        }
        flush()
        return tokens
    }

    private mutating func parse(_ token: Token) {
        var text = token.text
        var isExcluded = false

        if !token.startsQuoted, text.hasPrefix("-"), text.count > 1 {
            isExcluded = true
            text.removeFirst()
        }

        if !isExcluded, !token.startsQuoted, let colon = text.firstIndex(of: ":") {
            let key = text[..<colon].lowercased()
            let value = TabSearch.fold(String(text[text.index(after: colon)...]))
            if applyFilter(key: key, value: value) { return }
        }

        let folded = TabSearch.fold(text)
        guard !folded.isEmpty else { return }
        if isExcluded {
            excludes.append(folded)
        } else {
            includeGroups[includeGroups.count - 1].append(folded)
        }
    }

    /// Returns true when the token was consumed as a filter (including an ignored empty value).
    private mutating func applyFilter(key: String, value: String) -> Bool {
        let filterKeys = ["b", "browser", "d", "site", "w", "window", "is"]
        guard filterKeys.contains(key) else { return false }
        if value.isEmpty { return true }

        switch key {
        case "b", "browser":
            browsers.append(value)
        case "d", "site":
            sites.append(value)
        case "w", "window":
            guard let index = Int(value) else { return false }
            windows.append(index)
        default: // "is"
            switch value {
            case "active": requiresActive = true
            case "dup": requiresDuplicate = true
            case "yt": requiresYouTube = true
            default: return false
            }
        }
        return true
    }
}

/// Folded, precomputed searchable fields for one tab. Build once per data change, not per keystroke.
public struct TabSearchIndexEntry: Equatable, Sendable {
    public let title: String
    public let host: String
    public let url: String
    public let browserName: String
    public let browserKeys: [String]
}

public enum TabSearch {
    public static func fold(_ string: String) -> String {
        string.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: .current
        )
    }

    public static func entry(for tab: some SearchableTab) -> TabSearchIndexEntry {
        var host = tab.searchURL.host(percentEncoded: false) ?? ""
        host = fold(host)
        if host.hasPrefix("www.") { host.removeFirst(4) }
        let browser = tab.searchBrowser
        return TabSearchIndexEntry(
            title: fold(tab.searchTitle),
            host: host,
            url: fold(tab.searchURL.absoluteString),
            browserName: fold(browser.displayName),
            browserKeys: [fold(browser.displayName), fold(browser.rawValue)]
        )
    }

    public static func matches(
        _ entry: TabSearchIndexEntry,
        tab: some SearchableTab,
        query: TabSearchQuery,
        duplicateURLs: Set<String>
    ) -> Bool {
        if query.isEmpty { return true }
        if query.requiresActive && !tab.searchIsActive { return false }
        if query.requiresDuplicate && !duplicateURLs.contains(tab.searchURL.absoluteString) {
            return false
        }
        if query.requiresYouTube && !isYouTube(host: entry.host) { return false }
        if !query.windows.isEmpty && !query.windows.contains(tab.searchWindowIndex) { return false }
        if !query.sites.isEmpty && !query.sites.contains(where: { entry.host.contains($0) }) {
            return false
        }
        if !query.browsers.isEmpty
            && !query.browsers.contains(where: { prefix in
                entry.browserKeys.contains { $0.hasPrefix(prefix) }
            }) {
            return false
        }
        for token in query.excludes where matchesAnyField(entry, token) {
            return false
        }
        return query.includeGroups.contains { group in
            group.allSatisfy { matchesAnyField(entry, $0) }
        }
    }

    public static func score(_ entry: TabSearchIndexEntry, query: TabSearchQuery) -> Int {
        query.includes.reduce(0) { $0 + score(entry, token: $1) }
    }

    /// Matching tabs ordered best-first (then active tabs, then original order).
    public static func rank<T: SearchableTab & Identifiable>(
        _ tabs: [T],
        entries: [T.ID: TabSearchIndexEntry],
        query: TabSearchQuery,
        duplicateURLs: Set<String>
    ) -> [T] {
        var scored: [(offset: Int, tab: T, score: Int)] = []
        for (offset, tab) in tabs.enumerated() {
            let entry = entries[tab.id] ?? self.entry(for: tab)
            guard matches(entry, tab: tab, query: query, duplicateURLs: duplicateURLs) else { continue }
            scored.append((offset, tab, score(entry, query: query)))
        }
        scored.sort { left, right in
            if left.score != right.score { return left.score > right.score }
            if left.tab.searchIsActive != right.tab.searchIsActive { return left.tab.searchIsActive }
            return left.offset < right.offset
        }
        return scored.map(\.tab)
    }

    private static func matchesAnyField(_ entry: TabSearchIndexEntry, _ token: String) -> Bool {
        entry.title.contains(token) || entry.host.contains(token)
            || entry.url.contains(token) || entry.browserName.contains(token)
    }

    private static func score(_ entry: TabSearchIndexEntry, token: String) -> Int {
        if entry.title.hasPrefix(token) { return 120 }
        if startsWord(in: entry.title, token: token) { return 90 }
        if entry.host.hasPrefix(token) { return 80 }
        if entry.title.contains(token) { return 50 }
        if entry.host.contains(token) { return 40 }
        if entry.url.contains(token) { return 20 }
        if entry.browserName.contains(token) { return 10 }
        return 0
    }

    private static func startsWord(in text: String, token: String) -> Bool {
        var searchStart = text.startIndex
        while searchStart < text.endIndex,
              let range = text.range(of: token, range: searchStart..<text.endIndex) {
            if range.lowerBound == text.startIndex { return true }
            let previous = text[text.index(before: range.lowerBound)]
            if previous.isWhitespace || "-_/.:".contains(previous) { return true }
            searchStart = text.index(after: range.lowerBound)
        }
        return false
    }

    private static func isYouTube(host: String) -> Bool {
        host == "youtube.com" || host.hasSuffix(".youtube.com") || host == "youtu.be"
    }
}
