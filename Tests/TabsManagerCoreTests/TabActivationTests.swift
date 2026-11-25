import AppKit
import Testing
@testable import TabsManagerCore

struct TabActivationTests {
    @Test(arguments: [BrowserID.safari, .chromium])
    func scanKeepsBrowserIdentities(_ browser: BrowserID) async throws {
        let tabID = browser == .safari ? "" : "42"
        let output = ["3", "7", "1", "Example", "https://example.com/?t=12#part", "90", tabID]
            .joined(separator: "\u{1f}") + "\u{1e}"
        let tabs = try BrowserAutomation().parseTabs(output, browser: browser)
        let tab = try #require(tabs.first)

        #expect(tabs.count == 1)
        #expect(tab.windowIndex == 3)
        #expect(tab.tabIndex == 7)
        #expect(tab.isActive)
        #expect(tab.browserWindowID == "90")
        #expect(tab.browserTabID == (browser == .safari ? nil : "42"))
        #expect(tab.url.absoluteString == "https://example.com/?t=12#part")
    }

    @Test(arguments: ["", "90\u{1f}", "\u{1f}42"])
    func rejectsScanWithoutIdentities(_ identity: String) async {
        let output = "1\u{1f}1\u{1f}0\u{1f}Example\u{1f}https://example.com/\u{1f}" + identity
        #expect(throws: BrowserAutomationError.self) {
            try BrowserAutomation().parseTabs(output, browser: .chromium)
        }
    }

    @Test
    func chromiumUsesTabIdentityInsteadOfStalePosition() throws {
        let script = try TabActivationScript(tab: makeTab(browser: .chromium))
        #expect(script.arguments[1] == "42")
        #expect(script.source.contains("repeat with browserWindowID in windowIDs"))
        #expect(script.source.contains("id of every tab of targetWindow"))
        #expect(script.source.contains("item tabIndex of tabIDs as text"))
        #expect(script.source.contains("set active tab index of targetWindow to tabIndex"))
        #expect(!script.source.contains("window 3"))
        #expect(!script.source.contains("tab 7"))
        #expect(!script.source.contains("open location"))
    }

    @Test
    func safariRequiresUniqueURLInOriginalWindow() throws {
        let script = try TabActivationScript(tab: makeTab(browser: .safari))
        #expect(script.arguments[0] == "90")
        #expect(script.source.contains("considering case"))
        #expect(script.source.contains("if matchedIndex is not 0 then error"))
        #expect(script.source.contains("set current tab of targetWindow to tab matchedIndex"))
        #expect(!script.source.contains("open location"))
    }

    @Test
    func tabDataIsNotExecutableSource() throws {
        let url = try #require(URL(string: "https://example.com/тест?q=%22&list=PL123&t=12#part"))
        let tab = OpenTab(
            browser: .safari, windowIndex: 3, tabIndex: 7,
            title: "\" & do shell script \"not executable", url: url, isActive: false,
            browserWindowID: "90"
        )
        let script = try TabActivationScript(tab: tab)
        #expect(script.arguments[2] == url.absoluteString)
        #expect(!script.source.contains(url.absoluteString))
        #expect(!script.source.contains(tab.title))
    }

    @Test
    func refusesMissingIdentityOrUnsupportedBrowser() throws {
        let url = try #require(URL(string: "https://example.com"))
        for browser in [BrowserID.safari, .chromium, .firefox] {
            let tab = OpenTab(
                browser: browser, windowIndex: 1, tabIndex: 1,
                title: "Example", url: url, isActive: false
            )
            #expect(throws: BrowserAutomationError.self) {
                try TabActivationScript(tab: tab)
            }
        }
    }

    // Opt in on a Mac with these browsers installed. Compile only: never execute
    // the scripts or activate/modify the user's browser tabs during unit tests.
    @Test(
        .enabled(if: ProcessInfo.processInfo.environment["TABSMANAGER_TEST_SCRIPT_COMPILATION"] == "1"),
        arguments: [BrowserID.safari, .chrome, .chromium, .helium]
    )
    @MainActor
    func scriptsCompileAgainstInstalledBrowserDictionary(_ browser: BrowserID) async throws {
        let activation = try TabActivationScript(tab: makeTab(browser: browser))
        let automation = BrowserAutomation()
        let readScript = browser == .safari
            ? automation.safariReadScript(appName: browser.displayName)
            : automation.chromiumReadScript(appName: browser.displayName)

        for source in [activation.source, readScript] {
            let script = try #require(NSAppleScript(source: source))
            var error: NSDictionary?
            let compiled = script.compileAndReturnError(&error)
            #expect(compiled, "\(browser.displayName): \(String(describing: error))")
        }
    }

    private func makeTab(browser: BrowserID) throws -> OpenTab {
        OpenTab(
            browser: browser, windowIndex: 3, tabIndex: 7,
            title: "Example", url: try #require(URL(string: "https://example.com")), isActive: false,
            browserWindowID: "90", browserTabID: browser == .safari ? nil : "42"
        )
    }
}
