import Foundation
import Observation
import Testing
import TabsManagerCore
@testable import TabsManager

@MainActor
struct AppModelPerformanceTests {
    @Test
    func openSearchUpdatesOnceAndKeepsFullWindowCount() {
        let model = AppModel()
        model.applyOpenSnapshot([tab("1", title: "Spring"), tab("2", title: "Other", position: 2)])
        model.openSearchText = "spring"
        #expect(model.filteredOpenTabs.count == 1)
        #expect(model.openWindowGroups[0].tabs.count == 1)
        #expect(model.openWindowGroups[0].totalTabCount == 2)
        model.selectAllOpenTabs()
        #expect(model.selectedOpenCount == 1)
        model.openSearchText = "no-match"
        #expect(model.openWindowGroups.isEmpty)
        model.openSearchText = ""
        #expect(model.filteredOpenTabs.count == 2)
    }

    @Test
    func unchangedScanAndSelectionDoNotInvalidateGroups() {
        let model = AppModel()
        model.applyOpenSnapshot([tab("1", title: "Spring")])
        model.openSearchText = "spring"
        withObservationTracking {
            _ = model.openWindowGroups
            _ = model.filteredOpenTabs
        } onChange: {
            Issue.record("Unchanged rows should reuse the cached search results")
        }
        model.selectAllOpenTabs()
        model.applyOpenSnapshot([tab("1", title: "Spring")])
        #expect(model.selectedOpenCount == 1)
    }

    @Test
    func movedWindowPreservesGroupAndTabSelection() {
        let model = AppModel()
        model.applyOpenSnapshot([tab("1", title: "Spring")])
        let groupID = model.openWindowGroups[0].id
        let tabID = model.openTabs[0].id
        model.selectAllOpenTabs()
        model.applyOpenSnapshot([tab("1", title: "Spring", position: 4, window: 2)])
        #expect(model.openWindowGroups[0].id == groupID)
        #expect(model.openTabs[0].id == tabID)
        #expect(model.openWindowGroups[0].key.windowIndex == 2)
        #expect(model.selectedOpenTabIDs == [tabID])
        model.applyOpenSnapshot([])
        #expect(model.selectedOpenTabIDs.isEmpty)
        #expect(model.filteredOpenTabs.isEmpty)
    }

    @Test
    func archiveCacheTracksLoadDeleteAndRollback() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "archive.json")
        let repository = ArchiveRepository(fileURL: file)
        let records = [
            ArchivedTab(openTab: tab("1", title: "Café Spring")),
            ArchivedTab(openTab: tab("2", title: "Other", position: 2))
        ]
        try await repository.save(records)
        let model = AppModel(repository: repository)
        model.archivedSearchText = "cafe"
        await model.loadArchive()
        #expect(model.filteredArchivedTabs.map(\.id) == [records[0].id])
        model.selectAllArchivedTabs()
        await model.deleteSelectedArchiveTabs()
        #expect(model.archivedTabs.count == 1)
        #expect(model.archivedWindowGroups.isEmpty)
        model.archivedSearchText = ""
        #expect(model.filteredArchivedTabs.map(\.id) == [records[1].id])

        // Make the archive destination a directory to force an atomic-save failure.
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        model.selectAllArchivedTabs()
        await model.deleteSelectedArchiveTabs()
        #expect(model.alert != nil)
        #expect(model.filteredArchivedTabs.map(\.id) == [records[1].id])
        #expect(model.archivedWindowGroups.flatMap(\.tabs).map(\.id) == [records[1].id])
    }

    @Test
    func openAndArchivedSearchesAreIndependentAndSupportFilters() {
        let model = AppModel()
        model.applyOpenSnapshot([tab("1", title: "Spring"), tab("2", title: "Other", position: 2)])
        model.openSearchText = "spring b:chrom"
        #expect(model.filteredOpenTabs.count == 1)
        model.archivedSearchText = "zzz"
        #expect(model.filteredOpenTabs.count == 1)
        model.openSearchText = "is:dup"
        #expect(model.filteredOpenTabs.isEmpty)
    }

    @Test
    func searchToListFlowHelpers() {
        let model = AppModel()
        model.moveFromOpenSearchToList() // empty filter: nothing to select, must not crash
        #expect(model.selectedOpenTabIDs.isEmpty)
        model.applyOpenSnapshot([tab("1", title: "Spring"), tab("2", title: "Other", position: 2)])
        model.openSearchText = "other"
        let before = model.listFocusRequest
        model.moveFromOpenSearchToList()
        #expect(model.selectedOpenTabIDs == [model.filteredOpenTabs[0].id])
        #expect(model.listFocusRequest == before + 1)
        // An existing selection is kept.
        let kept = model.selectedOpenTabIDs
        model.openSearchText = ""
        model.moveFromOpenSearchToList()
        #expect(model.selectedOpenTabIDs == kept)
    }

    @Test
    func idBasedURLHelpersKeepListOrder() {
        let model = AppModel()
        model.applyOpenSnapshot([tab("1", title: "A"), tab("2", title: "B", position: 2), tab("3", title: "C", position: 3)])
        let ids = Set(model.openTabs.map(\.id))
        #expect(model.openURLs(for: ids).map(\.absoluteString) == [
            "https://example.com/1", "https://example.com/2", "https://example.com/3"
        ])
        #expect(model.openURLs(for: []).isEmpty)
        #expect(model.openTab(id: UUID()) == nil)
        #expect(!model.isFilteringOpen)
        model.openSearchText = "  "
        #expect(!model.isFilteringOpen)
        model.openSearchText = "a"
        #expect(model.isFilteringOpen)
    }

    @Test
    func requestsDoNothingWithEmptySelection() {
        let model = AppModel()
        model.requestHibernateSelected()
        model.requestCloseSelected()
        model.requestOpenAndRemoveSelected()
        model.requestDeleteRecordsSelected()
        model.requestOpenWithVeljaSelected()
        #expect(model.pendingConfirmation == nil)
    }

    @Test
    func requestsFreezeTheirTargets() {
        let model = AppModel()
        model.applyOpenSnapshot([tab("1", title: "A"), tab("2", title: "B", position: 2)])
        model.selectAllOpenTabs()
        let frozen = model.selectedOpenTabIDs
        model.requestHibernateSelected()
        model.clearOpenSelection()
        guard case .hibernate(let ids)? = model.pendingConfirmation else {
            Issue.record("expected a hibernate confirmation")
            return
        }
        #expect(ids == frozen)
        #expect(model.pendingConfirmation?.confirmLabel == "Save and Close 2 Tabs")
        model.requestCloseTabs(ids: [model.openTabs[0].id])
        #expect(model.pendingConfirmation?.confirmLabel == "Close 1 Tabs")
        model.requestOpenWithVelja(urls: [URL(string: "https://a.com")!])
        #expect(model.pendingConfirmation?.confirmLabel == "Open 1 Tabs")
    }

    @Test
    func confirmingDeleteActsOnCapturedIDsNotLiveSelection() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = ArchiveRepository(fileURL: directory.appending(path: "archive.json"))
        let records = [
            ArchivedTab(openTab: tab("1", title: "A")),
            ArchivedTab(openTab: tab("2", title: "B", position: 2))
        ]
        try await repository.save(records)
        let model = AppModel(repository: repository)
        await model.loadArchive()

        model.selectedArchivedTabIDs = [records[0].id]
        model.requestDeleteRecordsSelected()
        let pending = try #require(model.pendingConfirmation)
        model.selectedArchivedTabIDs = [records[1].id] // selection changes while dialog is open
        await model.confirm(pending)

        #expect(model.pendingConfirmation == nil)
        #expect(model.archivedTabs.map(\.id) == [records[1].id])
        #expect(model.selectedArchivedTabIDs == [records[1].id])
        #expect(try await repository.load().map(\.id) == [records[1].id])
    }

    @Test
    func selectDuplicatesKeepsOneCopyAndRespectsSearch() {
        let model = AppModel()
        model.applyOpenSnapshot([
            site("a", "https://a.com/x", position: 1), site("b", "https://a.com/x", position: 2),
            site("c", "https://b.com/y", position: 3), site("d", "https://b.com/y", position: 4),
            site("e", "https://c.com", position: 5)
        ])
        model.selectDuplicateOpenTabs()
        #expect(model.selectedOpenCount == 2)
        #expect(Set(model.openURLs(for: model.selectedOpenTabIDs).map(\.absoluteString)) == ["https://a.com/x", "https://b.com/y"])
        model.openSearchText = "a.com"
        model.selectDuplicateOpenTabs()
        #expect(model.selectedOpenCount == 1)
        model.openSearchText = "c.com"
        model.selectDuplicateOpenTabs()
        #expect(model.selectedOpenCount == 0)
    }

    @Test
    func siteGroupsSortByCountThenHostAndFollowSearch() {
        let model = AppModel()
        model.applyOpenSnapshot([
            site("1", "https://www.zeta.com/1", position: 1), site("2", "https://alpha.com/2", position: 2),
            site("3", "https://zeta.com/3", position: 3), site("4", "chrome://newtab", position: 4),
            site("5", "https://beta.com/5", position: 5)
        ])
        #expect(model.openSiteGroups.map(\.host) == ["zeta.com", "alpha.com", "beta.com", "Other"])
        #expect(model.openSiteGroups[0].tabs.count == 2)
        model.openSearchText = "alpha"
        #expect(model.openSiteGroups.map(\.host) == ["alpha.com"])
    }

    @Test
    func groupingSwitchKeepsSelectionAndSameWebsiteSelectsShownTabs() {
        defer { UserDefaults.standard.removeObject(forKey: "openGrouping") }
        let model = AppModel()
        model.applyOpenSnapshot([
            site("1", "https://a.com/1", position: 1), site("2", "https://a.com/2", position: 2),
            site("3", "https://b.com/3", position: 3)
        ])
        model.selectedOpenTabIDs = [model.openTabs[2].id]
        model.openGrouping = .website
        #expect(model.selectedOpenTabIDs == [model.openTabs[2].id])
        model.selectSameWebsite(as: [model.openTabs[0].id])
        #expect(model.selectedOpenCount == 3)
        model.clearOpenSelection()
        model.openSearchText = "a.com/1"
        model.selectSameWebsite(as: [model.openTabs[0].id])
        #expect(model.selectedOpenTabIDs == [model.openTabs[0].id]) // hidden a.com/2 is not added
    }

    @Test
    func deleteWindowDeletesOnlyTheShownRecordsOfThatWindow() async throws {
        let (model, repository, records, directory) = try await archiveFixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        model.archivedSearchText = "-b"
        let group = try #require(model.archivedWindowGroups.first)
        model.requestDeleteWindow(group)
        let pending = try #require(model.pendingConfirmation)
        #expect(pending.confirmLabel == "Delete 1 Records")
        await model.confirm(pending)

        #expect(model.archivedTabs.map(\.id) == [records[1].id])
        #expect(try await repository.load().map(\.id) == [records[1].id])
    }

    @Test
    func deleteRegistersUndoThatRestoresRecords() async throws {
        let (model, repository, records, directory) = try await archiveFixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manager = UndoManager()
        model.undoManager = manager

        await model.deleteArchiveRecords(ids: [records[0].id])
        #expect(manager.canUndo)
        #expect(manager.undoActionName == "Delete 1 Record")
        manager.undo()
        for _ in 0..<200 where model.archivedTabs.count < 2 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(Set(model.archivedTabs.map(\.id)) == Set(records.map(\.id)))
        for _ in 0..<200 {
            if try await repository.load().count == 2 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(try await repository.load().count == 2)
        #expect(!manager.canRedo)
    }

    @Test
    func revertArchiveKeepsRecordsSavedSince() async throws {
        let (model, repository, records, directory) = try await archiveFixture()
        defer { try? FileManager.default.removeItem(at: directory) }

        // Undo "save of record 0": remove it, but record 1 (saved since) must stay.
        await model.revertArchive(removing: [records[0].id], restoring: [])
        #expect(model.archivedTabs.map(\.id) == [records[1].id])
        await model.revertArchive(removing: [], restoring: [records[0]])
        #expect(Set(try await repository.load().map(\.id)) == Set(records.map(\.id)))
        // Restoring something already present does not duplicate it.
        await model.revertArchive(removing: [], restoring: [records[0]])
        #expect(model.archivedTabs.count == 2)
    }

    @Test
    func failedUndoSaveRaisesAlertAndKeepsState() async throws {
        let (model, _, records, directory) = try await archiveFixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "archive.json")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)

        await model.revertArchive(removing: [records[0].id], restoring: [])
        #expect(model.alert != nil)
        #expect(model.archivedTabs.count == 2)
    }

    @Test
    func resavingAfterWindowsReorderDoesNotReplaceAnotherWindowsRecord() async {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(repository: ArchiveRepository(fileURL: directory.appending(path: "archive.json")))
        let url = URL(string: "https://example.com/same")!
        func open(_ tabID: String, window: Int) -> OpenTab {
            OpenTab(browser: .chromium, windowIndex: window, tabIndex: 1, title: tabID, url: url,
                    isActive: false, browserWindowID: "window-\(tabID)", browserTabID: tabID)
        }

        model.applyOpenSnapshot([open("first", window: 1), open("second", window: 2)])
        await model.saveWindow(BrowserWindowKey(browser: .chromium, windowIndex: 1))
        // The two windows swap places, then the other one is saved from position 1.
        model.applyOpenSnapshot([open("second", window: 1), open("first", window: 2)])
        await model.saveWindow(BrowserWindowKey(browser: .chromium, windowIndex: 1))
        #expect(Set(model.archivedTabs.map(\.title)) == ["first", "second"])

        // Saving the same tab again still updates its record instead of adding one.
        await model.saveWindow(BrowserWindowKey(browser: .chromium, windowIndex: 1))
        #expect(model.archivedTabs.count == 2)
    }

    private func archiveFixture() async throws -> (AppModel, ArchiveRepository, [ArchivedTab], URL) {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let repository = ArchiveRepository(fileURL: directory.appending(path: "archive.json"))
        let records = [
            ArchivedTab(openTab: tab("1", title: "A")),
            ArchivedTab(openTab: tab("2", title: "B", position: 2))
        ]
        try await repository.save(records)
        let model = AppModel(repository: repository)
        await model.loadArchive()
        return (model, repository, records, directory)
    }

    private func site(_ id: String, _ url: String, position: Int) -> OpenTab {
        OpenTab(browser: .chromium, windowIndex: 1, tabIndex: position, title: "T\(id)",
                url: URL(string: url)!, isActive: false,
                browserWindowID: "stable-window", browserTabID: id)
    }

    private func tab(_ id: String, title: String, position: Int = 1, window: Int = 1) -> OpenTab {
        OpenTab(browser: .chromium, windowIndex: window, tabIndex: position,
                title: title, url: URL(string: "https://example.com/\(id)")!, isActive: false,
                browserWindowID: "stable-window", browserTabID: id)
    }
}
