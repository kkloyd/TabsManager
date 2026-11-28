import Testing
@testable import TabsManagerCore

struct BrowserIDTests {
    @Test
    func recognizesUngoogledChromium() {
        #expect(BrowserID.matching(bundleIdentifier: "io.ungoogled-software.ungoogled-chromium") == .chromium)
        #expect(BrowserID.matching(bundleIdentifier: "org.chromium.Chromium") == .chromium)
        #expect(BrowserID.chromium.bundleIdentifier == "org.chromium.Chromium")
        #expect(BrowserID.matching(bundleIdentifier: "com.example.unknown") == nil)
    }

    @Test
    func everyBrowserListsItsStandardIdentifierFirst() {
        for browser in BrowserID.allCases {
            #expect(browser.bundleIdentifiers.first == browser.bundleIdentifier)
            #expect(BrowserID.matching(bundleIdentifier: browser.bundleIdentifier) == browser)
        }
    }
}
