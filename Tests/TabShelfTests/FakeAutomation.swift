import Foundation
import TabShelfCore

/// Stands in for the browsers: scans return `scan`, and closes/restores are only recorded.
actor FakeAutomation: BrowserAutomating {
    private var scan: [OpenTab] = []
    private(set) var closed: [OpenTab] = []
    private(set) var restored: [ArchivedTab] = []

    func setScan(_ tabs: [OpenTab]) { scan = tabs }

    func activate(_ tab: OpenTab) async throws {}

    func readTabs(from descriptors: [BrowserDescriptor]) async -> ([OpenTab], [String]) {
        (scan, [])
    }

    func restore(_ tabs: [ArchivedTab]) async -> [String] {
        restored += tabs
        return []
    }

    func close(_ tabs: [OpenTab], closingEntireWindows: Set<BrowserWindowReference>) async -> [String] {
        closed += tabs
        scan.removeAll { tab in tabs.contains { $0.browserTabID == tab.browserTabID } }
        return []
    }
}
