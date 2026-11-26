import CoreGraphics
import Foundation
import Testing
@testable import TabsManagerCore

struct BrowserWindowTargetTests {
    private var target: BrowserWindowTarget { BrowserWindowTarget(bounds: bounds, title: "Selected tab") }
    private let bounds = CGRect(x: -900, y: 30, width: 800, height: 600)

    @Test
    func parsesBoundsOnSecondaryDisplay() throws {
        let parsed = try BrowserWindowTarget.parse("-900\n30\n-100\n630\nSelected tab\n", browser: .chrome)
        #expect(parsed.bounds == bounds)
        #expect(parsed.title == "Selected tab")
    }

    @Test(arguments: ["", "1\n2\n3", "1\n2\n3\n4", "nan\n2\n3\n4", "1\n2\ninf\n4", "3\n2\n1\n4"])
    func rejectsMalformedBounds(_ text: String) {
        #expect(throws: BrowserAutomationError.self) {
            try BrowserWindowTarget.parse(text, browser: .chrome)
        }
    }

    @Test
    func findsWindowAfterUnrelatedFrontWindow() {
        var front = window(id: 1)
        front[kCGWindowBounds as String] = CGRect(x: 0, y: 0, width: 400, height: 300).dictionaryRepresentation
        let rows = [front, window(id: 2, pid: 999), window(id: 3, layer: 3), window(id: 4, onScreen: false)]
        #expect(target.windowID(in: rows, pid: 42) == 4)
    }

    @Test
    func duplicateGeometryUsesTitleAcrossDesktops() {
        var front = window(id: 7)
        front[kCGWindowName as String] = "Other tab"
        #expect(target.windowID(in: [front, window(id: 8, onScreen: false)], pid: 42) == 8)
    }

    @Test
    func resolvesTitlesWhenPublicWindowListOmitsThem() {
        var front = window(id: 7)
        var selected = window(id: 8, onScreen: false)
        front.removeValue(forKey: kCGWindowName as String)
        selected.removeValue(forKey: kCGWindowName as String)
        #expect(target.windowID(in: [front, selected], pid: 42, readTitle: {
            $0 == 8 ? "Selected tab" : "Other tab"
        }) == 8)
        #expect(target.windowID(in: [selected], pid: 42) == 8)
    }

    @Test
    func refusesAmbiguousOrMissingWindows() {
        #expect(target.windowID(in: [window(id: 7), window(id: 8)], pid: 42) == nil)
        #expect(target.windowID(in: [], pid: 42) == nil)
        var changed = window(id: 7)
        changed[kCGWindowName as String] = "Changed title"
        #expect(target.windowID(in: [changed], pid: 42) == nil)
    }

    @Test
    func emptyPublicTitlesStillAllowAccessibilityTitleLookup() {
        var first = window(id: 7)
        var selected = window(id: 8, onScreen: false)
        first[kCGWindowName as String] = ""
        selected[kCGWindowName as String] = ""
        #expect(target.windowID(in: [first, selected], pid: 42, readTitle: {
            $0 == 8 ? "Selected tab" : "Other tab"
        }) == 8)
        #expect(target.windowID(in: [first, selected], pid: 42) == nil)
    }

    @Test
    func preservesMultilineWindowTitle() throws {
        let parsed = try BrowserWindowTarget.parse("-900\n30\n-100\n630\nFirst line\nSecond line", browser: .safari)
        #expect(parsed.title == "First line\nSecond line")
    }

    @Test
    func parsesRenamedWindowAndLiveTabTitleSeparately() throws {
        let parsed = try BrowserWindowTarget.parse(
            "-900\n30\n-100\n630\nResearch window\u{1e}Selected tab", browser: .chrome
        )
        #expect(parsed.title == "Research window")
        #expect(parsed.tabTitle == "Selected tab")
    }

    @Test(arguments: ["Google Chrome", "Chromium", "Helium"])
    func resolvesBrowserAndProfileLabels(_ browserName: String) {
        var other = window(id: 7)
        other[kCGWindowName as String] = "Other tab - \(browserName) - Personal"
        var selected = window(id: 8, onScreen: false)
        selected[kCGWindowName as String] = "Selected tab - \(browserName) - Work"
        let renamed = BrowserWindowTarget(bounds: bounds, title: "Research", tabTitle: "Selected tab")
        #expect(renamed.windowID(in: [other, selected], pid: 42, browserName: browserName) == 8)
    }

    @Test(arguments: ["Selected tab - Google Chrome", "Selected tab - Google Chrome (Incognito)",
                      "Selected tab - Google Chrome (Guest)"])
    func matchesAccessibilityLabelsWithNoNamedProfile(_ title: String) {
        #expect(target.matchesTitle(title, browserName: "Google Chrome"))
    }

    @Test
    func refusesAmbiguousProfileLabelsIncludingRawAndDecoratedTitles() {
        var second = window(id: 8)
        second[kCGWindowName as String] = "Selected tab - Google Chrome - Work"
        #expect(target.windowID(in: [window(id: 7), second], pid: 42, browserName: "Google Chrome") == nil)
        var first = window(id: 7)
        first[kCGWindowName as String] = "Selected tab - Google Chrome - Personal"
        #expect(target.windowID(in: [first, second], pid: 42, browserName: "Google Chrome") == nil)
    }

    @Test(arguments: ["Selected tab sequel - Google Chrome - Work", "Other Selected tab - Google Chrome",
                      "Selected tab - Google ChromeClone", "Selected tab - Firefox - Work"])
    func refusesSubstringAndBrowserNamePrefixMatches(_ title: String) {
        #expect(!target.matchesTitle(title, browserName: "Google Chrome"))
    }

    @Test(arguments: [("(302) Video - YouTube", "(305) Video - YouTube - Google Chrome - Work"),
                      ("(3) Video - YouTube", "Video - YouTube - Google Chrome"),
                      ("Video - YouTube", "(99+) Video - YouTube")])
    func ignoresUnreadCountPrefix(_ saved: String, _ live: String) {
        let target = BrowserWindowTarget(bounds: bounds, title: "Other", tabTitle: saved)
        #expect(target.matchesTitle(live, browserName: "Google Chrome"))
    }

    @Test
    func keepsParenthesesThatAreNotACount() {
        let target = BrowserWindowTarget(bounds: bounds, title: "(draft) Notes")
        #expect(!target.matchesTitle("Notes", browserName: "Google Chrome"))
        #expect(!target.matchesTitle("(2) Video", browserName: "Google Chrome"))
    }

    @Test
    func mainWindowFallbackRequiresMatchingBounds() {
        let rows = [window(id: 7), window(id: 8)]
        #expect(target.mainWindowID(8, in: rows) == 8)
        #expect(target.mainWindowID(9, in: rows) == nil)
        #expect(target.mainWindowID(nil, in: rows) == nil)
        let elsewhere = BrowserWindowTarget(bounds: CGRect(x: 5000, y: 0, width: 10, height: 10), title: "x")
        #expect(elsewhere.mainWindowID(8, in: rows) == nil)
    }

    private func window(id: UInt32, pid: Int32 = 42, layer: Int = 0, onScreen: Bool = true) -> [String: Any] {
        [kCGWindowName as String: "Selected tab",
         kCGWindowNumber as String: NSNumber(value: id),
         kCGWindowOwnerPID as String: NSNumber(value: pid),
         kCGWindowLayer as String: NSNumber(value: layer),
         kCGWindowBounds as String: bounds.dictionaryRepresentation,
         kCGWindowIsOnscreen as String: onScreen]
    }
}
