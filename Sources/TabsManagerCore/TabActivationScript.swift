import Foundation

/// Selects an existing Safari tab (the other browsers go through the extension).
/// Tab data is passed as arguments, never executable source.
struct TabActivationScript {
    let source: String
    let arguments: [String]

    init(tab: OpenTab) throws {
        guard tab.browser == .safari else {
            throw BrowserAutomationError.activationFailed(
                browser: tab.browser, message: "Only Safari tabs are shown through AppleScript."
            )
        }
        guard let windowID = tab.browserWindowID, !windowID.isEmpty else {
            throw BrowserAutomationError.activationFailed(
                browser: tab.browser, message: "Refresh Open Tabs and try again."
            )
        }
        arguments = [windowID, tab.url.absoluteString]
        source = Self.safari
    }

    // Safari has stable window IDs but no tab IDs. Require a unique URL within the original
    // window rather than guessing from a potentially stale index. The window's bounds and
    // titles come back as data for BrowserWindowTarget.
    private static let safari = """
    on run argv
        set wantedWindowID to item 1 of argv
        set wantedURL to item 2 of argv
        if application "Safari" is not running then error "The browser is no longer running. Refresh Open Tabs."
        tell application "Safari"
            repeat with browserWindow in windows
                if (id of browserWindow as text) is wantedWindowID then
                    set matchedWindowID to id of browserWindow
                    set targetWindow to window id matchedWindowID
                    set matchedIndex to 0
                    set tabURLs to URL of every tab of targetWindow
                    repeat with tabIndex from 1 to count of tabURLs
                        considering case
                            set isMatch to (item tabIndex of tabURLs is wantedURL)
                        end considering
                        if isMatch then
                            if matchedIndex is not 0 then error "Several tabs in this Safari window have the same URL. Choose the tab in Safari."
                            set matchedIndex to tabIndex
                        end if
                    end repeat
                    if matchedIndex is 0 then error "The tab has moved, navigated, or closed. Refresh Open Tabs."
                    set current tab of targetWindow to tab matchedIndex of targetWindow
                    set miniaturized of targetWindow to false
                    set index of targetWindow to 1
                    return my windowTarget(bounds of targetWindow, name of targetWindow, name of current tab of targetWindow)
                end if
            end repeat
        end tell
        error "The window is no longer open. Refresh Open Tabs."
    end run

    on windowTarget(windowRectangle, windowTitle, tabTitle)
        set {leftEdge, topEdge, rightEdge, bottomEdge} to windowRectangle
        return (leftEdge as text) & linefeed & (topEdge as text) & linefeed & (rightEdge as text) & linefeed & (bottomEdge as text) & linefeed & windowTitle & character id 30 & tabTitle
    end windowTarget
    """
}
