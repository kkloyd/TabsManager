import CoreGraphics
import Foundation
import Testing
@testable import TabsManagerCore

struct BrowserWindowTargetTests {
    private var target: BrowserWindowTarget { BrowserWindowTarget(bounds: bounds, title: "Selected tab") }
    private let bounds = CGRect(x: -900, y: 30, width: 800, height: 600)

    @Test
    func parsesBoundsOnSecondaryDisplay() throws {
        let parsed = try BrowserWindowTarget.parse("-900\n30\n-100\n630\nSelected tab\n", browser: .safari)
        #expect(parsed.bounds == bounds)
        #expect(parsed.title == "Selected tab")
    }

    @Test(arguments: ["", "1\n2\n3", "1\n2\n3\n4", "nan\n2\n3\n4", "1\n2\ninf\n4", "3\n2\n1\n4"])
    func rejectsMalformedBounds(_ text: String) {
        #expect(throws: BrowserAutomationError.self) {
            try BrowserWindowTarget.parse(text, browser: .safari)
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
    func refusesAmbiguousOrMissingWindows() {
        #expect(target.windowID(in: [window(id: 7), window(id: 8)], pid: 42) == nil)
        #expect(target.windowID(in: [], pid: 42) == nil)
        var changed = window(id: 7)
        changed[kCGWindowName as String] = "Changed title"
        #expect(target.windowID(in: [changed], pid: 42) == nil)
    }

    @Test
    func preservesMultilineWindowTitle() throws {
        let parsed = try BrowserWindowTarget.parse("-900\n30\n-100\n630\nFirst line\nSecond line", browser: .safari)
        #expect(parsed.title == "First line\nSecond line")
    }

    @Test
    func parsesRenamedWindowAndLiveTabTitleSeparately() throws {
        let parsed = try BrowserWindowTarget.parse(
            "-900\n30\n-100\n630\nResearch window\u{1e}Selected tab", browser: .safari
        )
        #expect(parsed.title == "Research window")
        #expect(parsed.tabTitle == "Selected tab")
    }

    @Test(arguments: [("(302) Video - YouTube", "(305) Video - YouTube"),
                      ("(3) Video - YouTube", "Video - YouTube"),
                      ("Video - YouTube", "(99+) Video - YouTube")])
    func ignoresUnreadCountPrefix(_ saved: String, _ live: String) {
        let target = BrowserWindowTarget(bounds: bounds, title: "Other", tabTitle: saved)
        #expect(target.matchesTitle(live))
    }

    @Test(arguments: ["Selected tab sequel", "Other Selected tab", "Selected tab - Safari"])
    func refusesSubstringMatches(_ title: String) {
        #expect(!target.matchesTitle(title))
    }

    @Test
    func keepsParenthesesThatAreNotACount() {
        let target = BrowserWindowTarget(bounds: bounds, title: "(draft) Notes")
        #expect(!target.matchesTitle("Notes"))
        #expect(!target.matchesTitle("(2) Video"))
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
