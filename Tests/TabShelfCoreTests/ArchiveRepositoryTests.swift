import Foundation
import Testing
@testable import TabShelfCore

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
}
