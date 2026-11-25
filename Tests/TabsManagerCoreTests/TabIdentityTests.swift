import Foundation
import Testing
@testable import TabsManagerCore

struct TabIdentityTests {
    @Test
    func chromiumKeepsIdentityAcrossMovesAndNavigation() {
        let old = tab(.chromium, window: 1, position: 3, tabID: "42")
        let moved = tab(.chromium, window: 2, position: 1, tabID: "42", url: "https://example.com/new")
        let result = TabIdentity.preservingIDs(in: [moved], from: [old])
        #expect(result[0].id == old.id)
        #expect(result[0].windowIndex == 2)
        #expect(result[0].url == moved.url)
    }

    @Test
    func safariKeepsUniqueURLAfterReorder() {
        let old = tab(.safari, window: 1, position: 3)
        let moved = tab(.safari, window: 2, position: 1)
        #expect(TabIdentity.preservingIDs(in: [moved], from: [old])[0].id == old.id)
    }

    @Test
    func safariNeverGuessesBetweenDuplicateURLs() {
        let old = [tab(.safari, position: 1), tab(.safari, position: 2)]
        let fresh = [tab(.safari, position: 1), tab(.safari, position: 2)]
        let result = TabIdentity.preservingIDs(in: fresh, from: old)
        #expect(result.map(\.id) == fresh.map(\.id))
        #expect(TabIdentity.preservingIDs(in: [fresh[0]], from: old)[0].id == fresh[0].id)
        #expect(TabIdentity.preservingIDs(in: fresh, from: [old[0]]).map(\.id) == fresh.map(\.id))
    }

    @Test
    func duplicateURLsInChromiumStayDistinctAndBrowserIDsAreScoped() {
        let old = [tab(.chrome, tabID: "1"), tab(.chromium, tabID: "1"), tab(.chromium, tabID: "2")]
        let fresh = [tab(.chromium, tabID: "2"), tab(.chromium, tabID: "1"), tab(.chrome, tabID: "1")]
        #expect(TabIdentity.preservingIDs(in: fresh, from: old).map(\.id) == old.reversed().map(\.id))
    }

    private func tab(
        _ browser: BrowserID, window: Int = 1, position: Int = 1,
        tabID: String? = nil, url: String = "https://example.com"
    ) -> OpenTab {
        OpenTab(browser: browser, windowIndex: window, tabIndex: position,
                title: "Example", url: URL(string: url)!, isActive: false,
                browserWindowID: "stable-window", browserTabID: tabID)
    }
}
