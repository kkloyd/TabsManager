import AppKit
import Foundation

public actor BrowserAutomation {
    private nonisolated static let unitSeparator = Character(UnicodeScalar(31))
    private nonisolated static let recordSeparator = Character(UnicodeScalar(30))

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
            // Selecting the tab returns its window's title. If the page retitles itself
            // afterwards (a reloading tab, a live unread count), select and read it once more.
            for attempt in 1...2 {
                diagnostic.beginStage(attempt == 1 ? "select-tab" : "select-tab-again")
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
                    break
                } catch is BrowserWindowActivator.Unresolved where attempt == 2 {
                    // The tab is selected and its window is the browser's front window; only
                    // pinpointing it failed. Bring the browser forward rather than show an error.
                    // macOS switches to that window's Desktop when the app activates.
                    diagnostic.beginStage("activate-browser")
                    guard let app = NSRunningApplication.runningApplications(
                        withBundleIdentifier: tab.browser.bundleIdentifier).first else {
                        throw BrowserAutomationError.activationFailed(
                            browser: tab.browser, message: "The browser is no longer running. Refresh Open Tabs.")
                    }
                    app.unhide()
                    app.activate()
                    diagnostic.matchedBy = "browser-only"
                } catch is BrowserWindowActivator.Unresolved {
                    continue
                }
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

    public func readTabs(from descriptors: [BrowserDescriptor]) async -> ([OpenTab], [String]) {
        let scripted = await readScriptedTabs(from: descriptors.filter(\.browser.supportsAppleScriptTabReading))
        var tabs = scripted.0
        var warnings = scripted.1
        for descriptor in descriptors where descriptor.browser.usesExtensionBridge {
            if let bridged = await bridge.tabs(for: descriptor.browser) {
                tabs += bridged
            } else {
                warnings.append(ExtensionBridgeError.notConnected(descriptor.browser).localizedDescription)
            }
        }
        return (tabs, warnings)
    }

    private func readScriptedTabs(from readable: [BrowserDescriptor]) async -> ([OpenTab], [String]) {
        await withTaskGroup(of: BrowserReadResult.self) { group in
            for (order, descriptor) in readable.enumerated() {
                group.addTask {
                    guard !Task.isCancelled else {
                        return BrowserReadResult(order: order, tabs: [], warning: nil)
                    }
                    do {
                        return BrowserReadResult(
                            order: order,
                            tabs: try self.readTabs(from: descriptor),
                            warning: nil
                        )
                    } catch {
                        return BrowserReadResult(
                            order: order,
                            tabs: [],
                            warning: error.localizedDescription
                        )
                    }
                }
            }

            var results: [BrowserReadResult] = []
            for await result in group {
                results.append(result)
            }
            results.sort { $0.order < $1.order }
            return (
                results.flatMap(\.tabs),
                results.compactMap(\.warning)
            )
        }
    }

    public func restore(_ tabs: [ArchivedTab]) async -> [String] {
        var warnings: [String] = []
        var viaOpen: [ArchivedTab] = []

        // With the extension connected, Firefox and Zen open the URLs in their front window.
        for (browser, group) in Dictionary(grouping: tabs, by: \.browser) {
            guard browser.usesExtensionBridge, await bridge.connectedBrowsers().contains(browser) else {
                viaOpen += group
                continue
            }
            do {
                try await bridge.open(group.map(\.url), in: browser)
            } catch {
                warnings.append(
                    BrowserAutomationError.restoreFailed(browser: browser, message: error.localizedDescription)
                        .localizedDescription
                )
            }
        }

        for tab in tabs where viaOpen.contains(tab) {
            let result = runProcess(
                executableURL: URL(filePath: "/usr/bin/open"),
                arguments: ["-b", tab.browser.bundleIdentifier, tab.url.absoluteString]
            )

            if result.status != 0 {
                warnings.append(
                    BrowserAutomationError.restoreFailed(
                        browser: tab.browser,
                        message: result.error.isEmpty ? "Unknown error" : result.error
                    ).localizedDescription
                )
            }
        }

        return warnings
    }

    public func close(
        _ tabs: [OpenTab],
        closingEntireWindows entireWindows: Set<BrowserWindowReference> = []
    ) async -> [String] {
        var warnings: [String] = []
        // By tab ID: a window closes by itself when its last tab does.
        for (browser, group) in Dictionary(grouping: tabs.filter(\.browser.usesExtensionBridge), by: \.browser) {
            do {
                try await bridge.close(group)
            } catch {
                warnings.append("Could not close tabs in \(browser.displayName): \(error.localizedDescription)")
            }
        }

        let grouped = Dictionary(grouping: tabs) {
            BrowserWindowReference(browser: $0.browser, windowIndex: $0.windowIndex)
        }

        let orderedWindows = grouped.keys.sorted {
            ($0.browser.displayName, -$0.windowIndex)
                < ($1.browser.displayName, -$1.windowIndex)
        }

        for window in orderedWindows {
            let browser = window.browser
            guard browser.supportsAppleScriptTabReading else { continue }

            if entireWindows.contains(window) {
                let script = """
                set targetWindowIndex to \(window.windowIndex)
                tell application "\(browser.displayName)"
                    close window targetWindowIndex
                end tell
                """
                let result = runAppleScript(script)
                if result.status != 0 {
                    warnings.append(
                        "Could not close Window \(window.windowIndex) in \(browser.displayName)."
                    )
                }
                continue
            }

            let orderedTabs = grouped[window, default: []].sorted { $0.tabIndex > $1.tabIndex }
            for tab in orderedTabs {
                let action = browser == .safari ? "close" : "delete"
                let script = """
                set targetTabIndex to \(tab.tabIndex)
                set targetWindowIndex to \(tab.windowIndex)
                tell application "\(browser.displayName)"
                    set targetWindow to window targetWindowIndex
                    set targetTab to tab targetTabIndex of targetWindow
                    tell targetTab to \(action)
                end tell
                """
                let result = runAppleScript(script)
                if result.status != 0 {
                    warnings.append("Could not close ‘\(tab.title)’ in \(browser.displayName).")
                }
            }
        }

        return warnings
    }

    private nonisolated func readTabs(from descriptor: BrowserDescriptor) throws -> [OpenTab] {
        let script = descriptor.browser == .safari
            ? safariReadScript(appName: descriptor.appName)
            : chromiumReadScript(appName: descriptor.appName)
        let result = runAppleScript(script)

        guard result.status == 0 else {
            throw BrowserAutomationError.scriptFailed(
                browser: descriptor.browser,
                message: result.error.isEmpty ? "Unknown automation error" : result.error
            )
        }

        return try parseTabs(result.output, browser: descriptor.browser)
    }

    nonisolated func parseTabs(_ output: String, browser: BrowserID) throws -> [OpenTab] {
        guard !output.isEmpty else { return [] }

        let records: [[Substring]]
        if output.contains(Self.recordSeparator) {
            records = output.split(separator: Self.recordSeparator).map {
                $0.split(separator: Self.unitSeparator, omittingEmptySubsequences: false)
            }
        } else {
            let fields = output.split(
                separator: Self.unitSeparator,
                omittingEmptySubsequences: false
            )
            guard fields.count.isMultiple(of: 7) else {
                throw BrowserAutomationError.malformedResponse(browser: browser)
            }
            records = stride(from: 0, to: fields.count, by: 7).map {
                Array(fields[$0 ..< $0 + 7])
            }
        }

        return try records.map { fields in
            guard fields.count == 7,
                  let windowIndex = Int(fields[0]),
                  let tabIndex = Int(fields[1]),
                  !fields[5].isEmpty,
                  browser == .safari || !fields[6].isEmpty,
                  let url = URL(string: String(fields[4])) else {
                throw BrowserAutomationError.malformedResponse(browser: browser)
            }

            return OpenTab(
                browser: browser,
                windowIndex: windowIndex,
                tabIndex: tabIndex,
                title: String(fields[3]),
                url: url,
                isActive: fields[2] == "1",
                browserWindowID: String(fields[5]),
                browserTabID: fields[6].isEmpty ? nil : String(fields[6])
            )
        }
    }

    nonisolated func chromiumReadScript(appName: String) -> String {
        """
        set unitSeparator to character id 31
        set recordSeparator to character id 30
        set collectedFields to {}

        tell application "\(appName)"
            repeat with windowIndex from 1 to count of windows
                set browserWindow to window windowIndex
                set activeIndex to active tab index of browserWindow
                set windowID to id of browserWindow as text
                set tabTitles to title of every tab of browserWindow
                set tabURLs to URL of every tab of browserWindow
                set tabIDs to id of every tab of browserWindow
                repeat with tabIndex from 1 to count of tabTitles
                    set activeFlag to "0"
                    if tabIndex is activeIndex then set activeFlag to "1"
                    set cleanTitle to my cleanText(item tabIndex of tabTitles as text, unitSeparator, recordSeparator)
                    set cleanURL to my cleanText(item tabIndex of tabURLs as text, unitSeparator, recordSeparator)
                    set end of collectedFields to windowIndex as text
                    set end of collectedFields to tabIndex as text
                    set end of collectedFields to activeFlag
                    set end of collectedFields to cleanTitle
                    set end of collectedFields to cleanURL
                    set end of collectedFields to windowID
                    set end of collectedFields to item tabIndex of tabIDs as text
                end repeat
            end repeat
        end tell

        return my joinText(collectedFields, unitSeparator)

        on cleanText(sourceText, unitSeparator, recordSeparator)
            if sourceText does not contain unitSeparator and sourceText does not contain recordSeparator then return sourceText
            set sourceText to my replaceText(unitSeparator, " ", sourceText)
            set sourceText to my replaceText(recordSeparator, " ", sourceText)
            return sourceText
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

    nonisolated func safariReadScript(appName: String) -> String {
        """
        set unitSeparator to character id 31
        set recordSeparator to character id 30
        set collectedFields to {}

        tell application "\(appName)"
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
                    set cleanTitle to my cleanText(item tabIndex of tabNames as text, unitSeparator, recordSeparator)
                    set cleanURL to my cleanText(item tabIndex of tabURLs as text, unitSeparator, recordSeparator)
                    set end of collectedFields to windowIndex as text
                    set end of collectedFields to tabIndex as text
                    set end of collectedFields to activeFlag
                    set end of collectedFields to cleanTitle
                    set end of collectedFields to cleanURL
                    set end of collectedFields to windowID
                    set end of collectedFields to ""
                end repeat
            end repeat
        end tell

        return my joinText(collectedFields, unitSeparator)

        on cleanText(sourceText, unitSeparator, recordSeparator)
            if sourceText does not contain unitSeparator and sourceText does not contain recordSeparator then return sourceText
            set sourceText to my replaceText(unitSeparator, " ", sourceText)
            set sourceText to my replaceText(recordSeparator, " ", sourceText)
            return sourceText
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

private struct BrowserReadResult: Sendable {
    let order: Int
    let tabs: [OpenTab]
    let warning: String?
}
