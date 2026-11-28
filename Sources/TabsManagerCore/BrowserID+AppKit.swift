import AppKit

extension BrowserID {
    /// Running instances under any of the browser's bundle identifiers.
    public var runningApplications: [NSRunningApplication] {
        bundleIdentifiers.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
    }

    /// The identifier of the copy on this Mac: a running one first, then an installed one.
    public var installedBundleIdentifier: String {
        if let running = runningApplications.first?.bundleIdentifier { return running }
        return bundleIdentifiers.first { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }
            ?? bundleIdentifier
    }

    public var applicationURL: URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: installedBundleIdentifier)
    }
}
