import Foundation
import TabsManagerCore

/// Stands in for the browsers: scans return `scan`, and closes/restores are only recorded.
actor FakeAutomation: BrowserAutomating {
    private var scan: [OpenTab] = []
    private(set) var closed: [OpenTab] = []
    private(set) var restored: [ArchivedTab] = []
    /// The browsers asked for in each read, in order.
    private(set) var reads: [Set<BrowserID>] = []

    func setScan(_ tabs: [OpenTab]) { scan = tabs }

    func activate(_ tab: OpenTab) async throws {}

    func readTabs(from descriptors: [BrowserDescriptor]) async -> ([OpenTab], [String]) {
        let wanted = Set(descriptors.map(\.browser))
        reads.append(wanted)
        return (scan.filter { wanted.contains($0.browser) }, [])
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
