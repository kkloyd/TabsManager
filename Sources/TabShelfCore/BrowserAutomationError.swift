import Foundation

public enum BrowserAutomationError: LocalizedError, Sendable {
    case scriptFailed(browser: BrowserID, message: String)
    case malformedResponse(browser: BrowserID)
    case restoreFailed(browser: BrowserID, message: String)
    case activationFailed(browser: BrowserID, message: String)

    public var errorDescription: String? {
        switch self {
        case let .scriptFailed(browser, message):
            "Could not read tabs from \(browser.displayName): \(message)"
        case let .malformedResponse(browser):
            "\(browser.displayName) returned tab data in an unexpected format."
        case let .restoreFailed(browser, message):
            "Could not restore a tab in \(browser.displayName): \(message)"
        case let .activationFailed(browser, message):
            "Could not show the tab in \(browser.displayName): \(message)"
        }
    }
}
