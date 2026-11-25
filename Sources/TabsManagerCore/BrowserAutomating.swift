import Foundation

/// What the app needs from the browsers. `BrowserAutomation` talks to real browsers;
/// tests supply a fake, so close/restore flows can be checked without touching tabs.
public protocol BrowserAutomating: Actor {
    func activate(_ tab: OpenTab) async throws
    func readTabs(from descriptors: [BrowserDescriptor]) async -> ([OpenTab], [String])
    func restore(_ tabs: [ArchivedTab]) async -> [String]
    func close(_ tabs: [OpenTab], closingEntireWindows: Set<BrowserWindowReference>) async -> [String]
}

extension BrowserAutomation: BrowserAutomating {}
