import CoreGraphics
import Foundation

/// AppleScript window IDs are browser session IDs, not WindowServer IDs.
/// Resolve the selected window by its returned geometry and title across all Spaces.
struct BrowserWindowTarget: Sendable {
    let bounds: CGRect
    let title: String
    var tabTitle: String? = nil

    static func parse(_ output: String, browser: BrowserID) throws -> Self {
        let fields = output.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", omittingEmptySubsequences: false)
        let numbers = fields.prefix(4).compactMap { Double($0) }
        guard fields.count >= 5, numbers.count == 4, numbers.allSatisfy(\.isFinite),
              numbers[2] > numbers[0], numbers[3] > numbers[1] else {
            throw BrowserAutomationError.activationFailed(
                browser: browser, message: "Could not identify the selected window. Refresh Open Tabs and try again."
            )
        }
        let titles = fields.dropFirst(4).joined(separator: "\n")
            .split(separator: "\u{1e}", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        return Self(
            bounds: CGRect(x: numbers[0], y: numbers[1], width: numbers[2] - numbers[0], height: numbers[3] - numbers[1]),
            title: titles[0], tabTitle: titles.count == 2 ? titles[1] : nil
        )
    }

    func windowID(
        in windows: [[String: Any]], pid: pid_t, browserName: String? = nil,
        readTitle: (CGWindowID) -> String? = { _ in nil }
    ) -> CGWindowID? {
        let candidates = windows.compactMap { window -> (id: CGWindowID, title: String?)? in
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
              (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
              let rect = window[kCGWindowBounds as String] as? NSDictionary,
              let actual = CGRect(dictionaryRepresentation: rect),
              matchesBounds(actual),
              let id = window[kCGWindowNumber as String] as? NSNumber,
              id.uint32Value != kCGNullWindowID else { return nil }
            let publicTitle = window[kCGWindowName as String] as? String
            return (id.uint32Value, publicTitle?.isEmpty == false ? publicTitle : readTitle(id.uint32Value))
        }

        // macOS window order can differ from browser order across Desktops.
        // Never break ties by preferring the current Desktop or the first row.
        let matching = candidates.filter { candidate in
            candidate.title.map { matchesTitle($0, browserName: browserName) } ?? false
        }
        if matching.count == 1 { return matching[0].id }
        if candidates.count == 1, candidates[0].title == nil { return candidates[0].id }
        return nil
    }

    /// Fallback when no title matches (Chrome's window title format varies): the browser's
    /// main window, which selecting the tab brought to the browser's front, if its bounds match.
    func mainWindowID(_ mainID: CGWindowID?, in windows: [[String: Any]]) -> CGWindowID? {
        guard let mainID else { return nil }
        let match = windows.contains { window in
            guard (window[kCGWindowNumber as String] as? NSNumber)?.uint32Value == mainID,
                  let rect = window[kCGWindowBounds as String] as? NSDictionary,
                  let actual = CGRect(dictionaryRepresentation: rect) else { return false }
            return matchesBounds(actual)
        }
        return match ? mainID : nil
    }

    func matchesTitle(_ actual: String, browserName: String? = nil) -> Bool {
        let actual = Self.normalized(actual)
        let titles = [title, tabTitle].compactMap { $0.map(Self.normalized) }
        if titles.contains(actual) { return true }
        guard let browserName, !browserName.isEmpty else { return false }
        // Chromium's accessible label uses the live tab title, followed by
        // the browser and optional profile. Do not use arbitrary substring
        // matching: a longer page title must not be mistaken for this tab.
        return titles.contains { title in
            guard !title.isEmpty else { return false }
            let prefix = title + " - " + browserName
            guard actual.hasPrefix(prefix) else { return false }
            let suffix = actual.dropFirst(prefix.count)
            return suffix.isEmpty || (suffix.hasPrefix(" - ") && suffix.count > 3)
                || (suffix.hasPrefix(" (") && suffix.hasSuffix(")"))
        }
    }

    /// Sites such as YouTube put an unread count in front of the title ("(302) Video - YouTube").
    /// It changes while the tab loads, notably when Chrome reloads a tab Memory Saver discarded,
    /// so it is ignored on both sides.
    static func normalized(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = trimmed.prefixMatch(of: /\(\d+\+?\)\s+/) else { return trimmed }
        return String(trimmed[match.range.upperBound...])
    }

    func matchesBounds(_ actual: CGRect) -> Bool {
        abs(actual.minX - bounds.minX) <= 1 && abs(actual.minY - bounds.minY) <= 1
            && abs(actual.width - bounds.width) <= 1 && abs(actual.height - bounds.height) <= 1
    }
}
