import AppKit
import Foundation

public actor BrowserAutomation {
    private nonisolated static let unitSeparator = Character(UnicodeScalar(31))

    private let bridge: ExtensionBridge

    public init(bridge: ExtensionBridge = .shared) {
        self.bridge = bridge
    }

    public func activate(_ tab: OpenTab) async throws {
        if tab.browser.usesExtensionBridge {
            return try await bridge.activate(tab)
        }
        var diagnostic = TabActivationDiagnostic(browser: tab.browser)
        do {
            let script = try TabActivationScript(tab: tab)
            guard diagnostic.accessibilityAllowed else {
                throw BrowserAutomationError.activationFailed(
                    browser: tab.browser,
                    message: "macOS has not approved this build of TabsManager for Accessibility. Quit TabsManager, remove its old entry in System Settings → Privacy & Security → Accessibility, add /Applications/TabsManager.app, and enable it. Then reopen TabsManager. This is needed to identify and focus windows on other Desktops."
                )
            }
            diagnostic.beginStage("select-tab")
            let result = runAppleScript(script.source, arguments: script.arguments)
            diagnostic.scriptStatus = result.status
            guard result.status == 0 else {
                throw BrowserAutomationError.activationFailed(
                    browser: tab.browser,
                    message: result.error.isEmpty ? "Refresh Open Tabs and try again." : result.error
                )
            }
            diagnostic.beginStage("parse-window")
            let target = try BrowserWindowTarget.parse(result.output, browser: tab.browser)
            do {
                try await BrowserWindowActivator.activate(browser: tab.browser, target: target, diagnostic: &diagnostic)
            } catch is BrowserWindowActivator.Unresolved {
                // The tab is selected and its window is Safari's front window; only pinpointing
                // it failed. Bring Safari forward rather than show an error: macOS switches to
                // that window's Desktop when the app activates.
                diagnostic.beginStage("activate-browser")
                guard let app = tab.browser.runningApplications.first else {
                    throw BrowserAutomationError.activationFailed(
                        browser: tab.browser, message: "The browser is no longer running. Refresh Open Tabs.")
                }
                app.unhide()
                app.activate()
                diagnostic.matchedBy = "browser-only"
            }
            diagnostic.outcome = "success"
            diagnostic.finishTiming()
            _ = try? diagnostic.save()
        } catch is CancellationError {
            diagnostic.outcome = "cancelled"
            diagnostic.finishTiming()
            _ = try? diagnostic.save()
            throw CancellationError()
        } catch {
            diagnostic.finishTiming()
            throw TabActivationFailure(
                diagnosticURL: try? diagnostic.save(),
                needsAccessibility: !diagnostic.accessibilityAllowed,
                message: error.localizedDescription
            )
        }
    }

    public func readTabs(from browsers: [BrowserID]) async -> ([OpenTab], [String]) {
        var tabs: [OpenTab] = []
        var warnings: [String] = []
        for browser in browsers {
            if browser.usesExtensionBridge {
                if let bridged = await bridge.tabs(for: browser) {
                    tabs += bridged
                } else {
                    warnings.append(ExtensionBridgeError.notConnected(browser).localizedDescription)
                }
                continue
            }
            do {
                tabs += try readSafariTabs()
            } catch {
                warnings.append(error.localizedDescription)
            }
        }
        return (tabs, warnings)
    }

    /// Opens the records in their browsers' front windows. A browser that is not running is
    /// launched first (the app asked the user), then its extension is given time to connect.
    public func restore(_ tabs: [ArchivedTab]) async -> [String] {
        var warnings: [String] = []
        for (browser, group) in Dictionary(grouping: tabs, by: \.browser).sorted(by: { $0.key.displayName < $1.key.displayName }) {
            do {
                if browser.usesExtensionBridge {
                    try await launchIfNeeded(browser)
                    try await bridge.open(group.map(\.url), in: browser)
                } else {
                    try openInSafari(group.map(\.url))
                }
            } catch {
                warnings.append(
                    BrowserAutomationError.restoreFailed(browser: browser, message: error.localizedDescription)
                        .localizedDescription
                )
            }
        }
        return warnings
    }

    /// How long a launched browser gets to start and connect its extension.
    static let launchTimeout: Duration = .seconds(20)
    /// How long a running browser gets to reconnect its extension.
    static let reconnectTimeout: Duration = .seconds(12)

    private func launchIfNeeded(_ browser: BrowserID) async throws {
        if await bridge.connectedBrowsers().contains(browser) { return }
        if !browser.runningApplications.isEmpty {
            // Running without the extension connected: it may be starting up, or waiting to
            // retry (every few seconds; a sleeping Chromium service worker wakes every 30 s).
            guard await bridge.waitForConnection(browser, timeout: Self.reconnectTimeout) else {
                throw ExtensionBridgeError.notConnected(browser)
            }
            return
        }
        guard let appURL = browser.applicationURL else {
            throw BrowserAutomationError.restoreFailed(browser: browser, message: "\(browser.displayName) is not installed.")
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
        guard await bridge.waitForConnection(browser, timeout: Self.launchTimeout) else {
            throw ExtensionBridgeError.notInstalled(browser)
        }
    }

    private nonisolated func openInSafari(_ urls: [URL]) throws {
        let result = runProcess(
            executableURL: URL(filePath: "/usr/bin/open"),
            arguments: ["-b", BrowserID.safari.bundleIdentifier] + urls.map(\.absoluteString)
        )
        guard result.status == 0 else {
            throw BrowserAutomationError.restoreFailed(
                browser: .safari, message: result.error.isEmpty ? "Unknown error" : result.error
            )
        }
    }

    /// Extension browsers close by tab ID (a window closes with its last tab). Safari goes by
    /// position: whole windows at once, other tabs from the highest index down.
    public func close(
        _ tabs: [OpenTab],
        closingEntireWindows entireWindows: Set<BrowserWindowReference> = []
    ) async -> [String] {
        var warnings: [String] = []
        for (browser, group) in Dictionary(grouping: tabs.filter(\.browser.usesExtensionBridge), by: \.browser) {
            do {
                try await bridge.close(group)
            } catch {
                warnings.append("Could not close tabs in \(browser.displayName): \(error.localizedDescription)")
            }
        }

        let safariWindows = Dictionary(grouping: tabs.filter { $0.browser == .safari }) {
            BrowserWindowReference(browser: $0.browser, windowIndex: $0.windowIndex)
        }
        // Highest window first, so closing one does not renumber the next.
        for window in safariWindows.keys.sorted(by: { $0.windowIndex > $1.windowIndex }) {
            if entireWindows.contains(window) {
                let result = runAppleScript("""
                tell application "Safari" to close window \(window.windowIndex)
                """)
                if result.status != 0 {
                    warnings.append("Could not close Window \(window.windowIndex) in Safari.")
                }
                continue
            }
            for tab in safariWindows[window, default: []].sorted(by: { $0.tabIndex > $1.tabIndex }) {
                let result = runAppleScript("""
                tell application "Safari" to close tab \(tab.tabIndex) of window \(tab.windowIndex)
                """)
                if result.status != 0 {
                    warnings.append("Could not close ‘\(tab.title)’ in Safari.")
                }
            }
        }
        return warnings
    }

    private nonisolated func readSafariTabs() throws -> [OpenTab] {
        let result = runAppleScript(safariReadScript)
        guard result.status == 0 else {
            throw BrowserAutomationError.scriptFailed(
                browser: .safari,
                message: result.error.isEmpty ? "Unknown automation error" : result.error
            )
        }
        return try parseSafariTabs(result.output)
    }

    /// Safari's tabs as one string: 6 fields per tab separated by U+001F (window index, tab
    /// index, active flag, title, URL, window ID), with U+001F replaced by a space in titles and URLs.
    nonisolated func parseSafariTabs(_ output: String) throws -> [OpenTab] {
        guard !output.isEmpty else { return [] }
        let fields = output.split(separator: Self.unitSeparator, omittingEmptySubsequences: false)
        guard fields.count.isMultiple(of: 6) else {
            throw BrowserAutomationError.malformedResponse(browser: .safari)
        }
        return try stride(from: 0, to: fields.count, by: 6).map { start in
            let field = fields[start ..< start + 6].map(String.init)
            guard let windowIndex = Int(field[0]), let tabIndex = Int(field[1]),
                  !field[5].isEmpty, let url = URL(string: field[4]) else {
                throw BrowserAutomationError.malformedResponse(browser: .safari)
            }
            return OpenTab(
                browser: .safari, windowIndex: windowIndex, tabIndex: tabIndex,
                title: field[3], url: url, isActive: field[2] == "1", browserWindowID: field[5]
            )
        }
    }

    nonisolated var safariReadScript: String {
        """
        set unitSeparator to character id 31
        set collectedFields to {}

        tell application "Safari"
            repeat with windowIndex from 1 to count of windows
                set browserWindow to window windowIndex
                set activeTab to current tab of browserWindow
                set windowID to id of browserWindow as text
                set tabNames to name of every tab of browserWindow
                set tabURLs to URL of every tab of browserWindow
                repeat with tabIndex from 1 to count of tabNames
                    set browserTab to tab tabIndex of browserWindow
                    set activeFlag to "0"
                    if browserTab is activeTab then set activeFlag to "1"
                    set cleanTitle to my cleanText(item tabIndex of tabNames as text, unitSeparator)
                    set cleanURL to my cleanText(item tabIndex of tabURLs as text, unitSeparator)
                    set end of collectedFields to windowIndex as text
                    set end of collectedFields to tabIndex as text
                    set end of collectedFields to activeFlag
                    set end of collectedFields to cleanTitle
                    set end of collectedFields to cleanURL
                    set end of collectedFields to windowID
                end repeat
            end repeat
        end tell

        return my joinText(collectedFields, unitSeparator)

        on cleanText(sourceText, unitSeparator)
            if sourceText does not contain unitSeparator then return sourceText
            return my replaceText(unitSeparator, " ", sourceText)
        end cleanText

        on replaceText(needle, replacement, sourceText)
            set previousDelimiters to AppleScript's text item delimiters
            set AppleScript's text item delimiters to needle
            set sourceParts to text items of sourceText
            set AppleScript's text item delimiters to replacement
            set sourceText to sourceParts as text
            set AppleScript's text item delimiters to previousDelimiters
            return sourceText
        end replaceText

        on joinText(parts, delimiterText)
            if (count of parts) is 0 then return ""
            set previousDelimiters to AppleScript's text item delimiters
            set AppleScript's text item delimiters to delimiterText
            set joinedText to parts as text
            set AppleScript's text item delimiters to previousDelimiters
            return joinedText
        end joinText
        """
    }

    private nonisolated func runAppleScript(_ script: String, arguments: [String] = []) -> ProcessResult {
        runProcess(
            executableURL: URL(filePath: "/usr/bin/osascript"),
            arguments: ["-e", script] + arguments
        )
    }

    private nonisolated func runProcess(executableURL: URL, arguments: [String]) -> ProcessResult {
        ProcessRunner.run(executableURL: executableURL, arguments: arguments)
    }
}
