import Foundation

/// Groups URLs by website: lowercase host without a leading `www.`.
/// Non-web URLs (chrome://, about:, file:) share one "Other" group.
public enum SiteKey {
    public static let other = "Other"

    public static func host(for url: URL) -> String {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = url.host(percentEncoded: false)?.lowercased(), !host.isEmpty else {
            return other
        }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }
}
