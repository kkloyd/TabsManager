import Foundation
import Testing
@testable import TabsManagerCore

struct ArchiveRepositoryTests {
    @Test
    func roundTripsArchive() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "Tab Shelf Tests", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let fileURL = directory.appending(path: "archive.json")
        let repository = ArchiveRepository(fileURL: fileURL)
        let openTab = OpenTab(
            browser: .helium,
            windowIndex: 1,
            tabIndex: 2,
            title: "A useful page",
            url: try #require(URL(string: "https://example.com")),
            isActive: false
        )
        let archivedTab = ArchivedTab(
            openTab: openTab,
            archivedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )

        try await repository.save([archivedTab])
        let loadedTabs = try await repository.load()

        #expect(loadedTabs == [archivedTab])
    }

    @Test
    func identifiesTheSameTabWhenResavingAWindow() throws {
        let url = try #require(URL(string: "https://example.com/article"))
        let original = OpenTab(
            browser: .chromium,
            windowIndex: 2,
            tabIndex: 3,
            title: "Original title",
            url: url,
            isActive: false
        )
        let refreshed = OpenTab(
            browser: .chromium,
            windowIndex: 2,
            tabIndex: 7,
            title: "Updated title",
            url: url,
            isActive: true
        )

        #expect(ArchivedTab(openTab: original).matches(refreshed))
    }

    private func openTab(
        browser: BrowserID = .chromium, window: Int = 1, url: String = "https://example.com/a",
        windowID: String? = nil, tabID: String? = nil
    ) -> OpenTab {
        OpenTab(
            browser: browser, windowIndex: window, tabIndex: 1, title: "t",
            url: URL(string: url)!, isActive: false,
            browserWindowID: windowID, browserTabID: tabID
        )
    }

    @Test
    func tabIDFollowsTheTabAcrossWindows() {
        let saved = ArchivedTab(openTab: openTab(window: 1, windowID: "w1", tabID: "t1"))
        #expect(saved.matches(openTab(window: 3, windowID: "w9", tabID: "t1")))
        #expect(!saved.matches(openTab(window: 1, windowID: "w1", tabID: "t2")))
        #expect(!saved.matches(openTab(url: "https://example.com/other", windowID: "w1", tabID: "t1")))
        #expect(!saved.matches(openTab(browser: .chrome, windowID: "w1", tabID: "t1")))
    }

    @Test
    func windowIDDecidesWhenThereIsNoTabID() {
        let saved = ArchivedTab(openTab: openTab(browser: .safari, window: 1, windowID: "w1"))
        #expect(saved.matches(openTab(browser: .safari, window: 2, windowID: "w1")))
        #expect(!saved.matches(openTab(browser: .safari, window: 1, windowID: "w2")))
    }

    @Test
    func storesBrowserIDsAndStillLoadsOlderArchives() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "archive.json")
        let repository = ArchiveRepository(fileURL: file)

        try await repository.save([ArchivedTab(openTab: openTab(windowID: "w1", tabID: "t1"))])
        let stored = try await repository.load()
        #expect(stored.first?.originalBrowserWindowID == "w1")
        #expect(stored.first?.originalBrowserTabID == "t1")

        // Shape written by earlier versions: no browser ID keys.
        let legacy = """
        {"version":1,"tabs":[{"archivedAt":1700000000000,"browser":"chromium",
        "id":"6F1C2A9E-3B7D-4C55-9E0A-1B2C3D4E5F60","originalTabIndex":1,"originalWindowIndex":2,
        "title":"Old","url":"https://example.com/a","wasActive":false}]}
        """
        try Data(legacy.utf8).write(to: file)
        let old = try #require(try await repository.load().first)
        #expect(old.originalBrowserWindowID == nil)
        #expect(old.originalBrowserTabID == nil)
        #expect(old.matches(openTab(window: 2, windowID: "w1", tabID: "t1")))
        #expect(!old.matches(openTab(window: 1, windowID: "w1", tabID: "t1")))
    }
}
