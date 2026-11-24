import Foundation

public enum VeljaRequestError: LocalizedError {
    case emptySelection
    case unsupportedURL
    case invalidRequest

    public var errorDescription: String? {
        switch self {
        case .emptySelection:
            "Select at least one tab to open with Velja."
        case .unsupportedURL:
            "Open with Velja supports web links (HTTP and HTTPS) only. Deselect browser-internal or local pages and try again. No links were sent."
        case .invalidRequest:
            "Could not prepare the links for Velja. No links were sent."
        }
    }
}
