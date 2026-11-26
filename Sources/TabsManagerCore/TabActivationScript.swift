import Foundation

/// Selects an existing tab. Tab data is passed as arguments, never executable source.
struct TabActivationScript {
    let source: String
    let arguments: [String]

    init(tab: OpenTab) throws {
        guard tab.browser.supportsAppleScriptTabReading else {
            throw BrowserAutomationError.activationFailed(
                browser: tab.browser, message: "This browser needs a tab bridge first."
            )
        }
        guard let windowID = tab.browserWindowID, !windowID.isEmpty,
              tab.browser == .safari || !(tab.browserTabID ?? "").isEmpty else {
            throw BrowserAutomationError.activationFailed(
                browser: tab.browser, message: "Refresh Open Tabs and try again."
            )
        }

        arguments = [windowID, tab.browserTabID ?? "", tab.url.absoluteString]
        source = tab.browser == .safari ? Self.safari : Self.chromium(tab.browser)
    }

    // The title and bounds are returned as data, never executable source.
    private static let boundsHandler = """
    on windowTarget(windowRectangle, windowTitle, tabTitle)
        set {leftEdge, topEdge, rightEdge, bottomEdge} to windowRectangle
        return (leftEdge as text) & linefeed & (topEdge as text) & linefeed & (rightEdge as text) & linefeed & (bottomEdge as text) & linefeed & windowTitle & character id 30 & tabTitle
    end windowTarget
    """

    private static func chromium(_ browser: BrowserID) -> String {
        """
        on run argv
            set wantedWindowID to item 1 of argv as integer
            set wantedTabID to item 2 of argv
            if application "\(browser.displayName)" is not running then error "The browser is no longer running. Refresh Open Tabs."
            tell application "\(browser.displayName)"
                set windowIDs to id of every window
                -- Try the original window first, then find tabs moved elsewhere.
                if windowIDs contains wantedWindowID then
                    set orderedWindowIDs to {wantedWindowID}
                    repeat with candidateID in windowIDs
                        if (candidateID as integer) is not wantedWindowID then set end of orderedWindowIDs to (candidateID as integer)
                    end repeat
                    set windowIDs to orderedWindowIDs
                end if
                repeat with browserWindowID in windowIDs
                    set targetWindow to window id (browserWindowID as integer)
                    -- One browser request per window, rather than per tab.
                    set tabIDs to id of every tab of targetWindow
                    repeat with tabIndex from 1 to count of tabIDs
                        if (item tabIndex of tabIDs as text) is wantedTabID then
                            set active tab index of targetWindow to tabIndex
                            set minimized of targetWindow to false
                            set index of targetWindow to 1
                            -- A tab Memory Saver discarded reloads now and changes its title.
                            -- Read the title once it has loaded (at most 3 seconds).
                            -- Browsers without the loading property skip the wait.
                            try
                                repeat 30 times
                                    if not (loading of active tab of targetWindow) then exit repeat
                                    delay 0.1
                                end repeat
                            end try
                            return my windowTarget(bounds of targetWindow, name of targetWindow, title of active tab of targetWindow)
                        end if
                    end repeat
                end repeat
            end tell
            error "The tab is no longer open. Refresh Open Tabs."
        end run
        \(Self.boundsHandler)
        """
    }

    // Safari has stable window IDs but no tab IDs. Require a unique URL within
    // the original window rather than guessing from a potentially stale index.
    private static let safari = """
    on run argv
        set wantedWindowID to item 1 of argv
        set wantedURL to item 3 of argv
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
    \(boundsHandler)
    """
}
