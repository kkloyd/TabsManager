import Foundation
import Testing
@testable import TabsManagerCore

struct DuplicateFinderTests {
    private func tab(_ url: String, window: Int = 1, position: Int, active: Bool = false) -> OpenTab {
        OpenTab(
            browser: .chrome, windowIndex: window, tabIndex: position,
            title: "t", url: URL(string: url)!, isActive: active
        )
    }

    @Test
    func findsOnlyRepeatedURLs() {
        let tabs = [tab("https://a.com", position: 1), tab("https://a.com", position: 2), tab("https://b.com", position: 3)]
        #expect(DuplicateFinder.duplicateURLs(in: tabs) == ["https://a.com"])
    }

    @Test
    func keepsFirstCopyWhenNoneActive() {
        let first = tab("https://a.com", position: 1)
        let second = tab("https://a.com", position: 2)
        let other = tab("https://b.com", position: 3)
        #expect(DuplicateFinder.extraCopies(in: [second, other, first]) == [second.id])
    }

    @Test
    func keepsActiveCopy() {
        let first = tab("https://a.com", position: 1)
        let active = tab("https://a.com", window: 2, position: 1, active: true)
        let third = tab("https://a.com", position: 5)
        #expect(DuplicateFinder.extraCopies(in: [first, active, third]) == [first.id, third.id])
    }
}
