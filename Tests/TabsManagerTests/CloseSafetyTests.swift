import Foundation
import Testing
import TabsManagerCore
@testable import TabsManager

/// Closing goes by tab position, so every close rescans first. These use a fake browser.
@MainActor
struct CloseSafetyTests {
    private func tab(_ id: String, window: Int, position: Int, browser: BrowserID = .chromium) -> OpenTab {
        OpenTab(browser: browser, windowIndex: window, tabIndex: position, title: id,
                url: URL(string: "https://example.com/\(id)")!, isActive: false,
                browserWindowID: "w-\(window)", browserTabID: id)
    }

    private func makeModel() -> (AppModel, FakeAutomation, URL) {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let fake = FakeAutomation()
        let model = AppModel(
            automation: fake,
            repository: ArchiveRepository(fileURL: directory.appending(path: "archive.json")),
            runningBundleIDs: { Set(BrowserID.allCases.map(\.bundleIdentifier)) }
        )
        return (model, fake, directory)
    }

    @Test
    func hibernateClosesTheTabAtItsCurrentPosition() async throws {
        let (model, fake, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        model.applyOpenSnapshot([tab("a", window: 1, position: 1), tab("b", window: 1, position: 2)])
        let id = try #require(model.openTabs.first { $0.title == "a" }?.id)

        // The user drags tab "a" to the end before the action runs.
        await fake.setScan([tab("b", window: 1, position: 1), tab("a", window: 1, position: 2)])
        #expect(await model.hibernate(ids: [id]))

        let closed = await fake.closed
        #expect(closed.map(\.title) == ["a"])
        #expect(closed.first?.tabIndex == 2)
        #expect(model.archivedTabs.map(\.title) == ["a"])
    }

    @Test
    func nothingIsSavedOrClosedWhenATabCannotBeFound() async {
        let (model, fake, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        model.applyOpenSnapshot([tab("a", window: 1, position: 1), tab("b", window: 1, position: 2)])
        let ids = Set(model.openTabs.map(\.id))

        await fake.setScan([tab("b", window: 1, position: 1)]) // "a" was closed meanwhile
        #expect(!(await model.hibernate(ids: ids)))
        await model.closeTabs(ids: ids)

        #expect(await fake.closed.isEmpty)
        #expect(model.archivedTabs.isEmpty)
        #expect(model.alert?.title == "Nothing was closed")
    }

    @Test
    func windowConfirmationKeepsTheWindowItWasAskedAbout() async throws {
        let (model, fake, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = [tab("a", window: 1, position: 1)]
        let second = [tab("x", window: 2, position: 1), tab("y", window: 2, position: 2)]
        model.applyOpenSnapshot(first + second)
        model.requestHibernateWindow(BrowserWindowKey(browser: .chromium, windowIndex: 1))
        let pending = try #require(model.pendingConfirmation)
        #expect(pending.confirmLabel == "Save and Close Window (1 Tabs)")

        // The windows swap places while the dialog is open.
        let swapped = [tab("x", window: 1, position: 1), tab("y", window: 1, position: 2), tab("a", window: 2, position: 1)]
        model.applyOpenSnapshot(swapped)
        await fake.setScan(swapped)
        await model.confirm(pending)

        #expect(await fake.closed.map(\.title) == ["a"])
    }

    @Test
    func closeWindowClosesOnlyThatWindowWithoutSaving() async throws {
        let (model, fake, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tabs = [tab("a", window: 1, position: 1), tab("x", window: 2, position: 1), tab("y", window: 2, position: 2)]
        model.applyOpenSnapshot(tabs)
        await fake.setScan(tabs)
        model.requestCloseWindow(BrowserWindowKey(browser: .chromium, windowIndex: 2))
        let pending = try #require(model.pendingConfirmation)
        #expect(pending.confirmLabel == "Close Window (2 Tabs)")
        await model.confirm(pending)

        #expect(Set(await fake.closed.map(\.title)) == ["x", "y"])
        #expect(model.archivedTabs.isEmpty)
    }

    @Test
    func undoOfCloseReopensTheClosedURLs() async throws {
        let (model, fake, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manager = UndoManager()
        model.undoManager = manager
        let tabs = [tab("a", window: 1, position: 1), tab("b", window: 1, position: 2)]
        model.applyOpenSnapshot(tabs)
        await fake.setScan(tabs)
        let id = try #require(model.openTabs.first { $0.title == "a" }?.id)

        await model.closeTabs(ids: [id])
        #expect(manager.undoActionName == "Close 1 Tab")
        manager.undo()
        for _ in 0..<200 where await fake.restored.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await fake.restored.map(\.url.absoluteString) == ["https://example.com/a"])
        #expect(model.pendingConfirmation == nil)
    }

    @Test
    func undoReopeningManyTabsAsksFirstAndCancelKeepsIt() async throws {
        let (model, fake, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manager = UndoManager()
        model.undoManager = manager
        let count = AppModel.undoReopenConfirmationThreshold + 1
        let tabs = (1...count).map { tab("t\($0)", window: 1, position: $0) }
        model.applyOpenSnapshot(tabs)
        await fake.setScan(tabs)

        await model.closeTabs(ids: Set(model.openTabs.map(\.id)))
        manager.undo()
        let pending = try #require(model.pendingConfirmation)
        #expect(pending.confirmLabel == "Reopen \(count) Tabs")
        #expect(await fake.restored.isEmpty)

        // Cancel: nothing opens, and the undo is offered again.
        model.cancelConfirmation()
        #expect(model.pendingConfirmation == nil)
        #expect(manager.canUndo)
        #expect(manager.undoActionName == "Close \(count) Tabs")

        manager.undo()
        let again = try #require(model.pendingConfirmation)
        model.pendingConfirmation = nil
        await model.confirm(again)
        #expect(await fake.restored.count == count)
        #expect(!manager.canUndo)
    }

    @Test
    func closeRereadsOnlyTheBrowsersItTouches() async throws {
        let (model, fake, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        let chromium = [tab("a", window: 1, position: 1), tab("b", window: 1, position: 2)]
        let safari = tab("s", window: 1, position: 1, browser: .safari)
        model.applyOpenSnapshot(chromium + [safari])
        await fake.setScan(chromium + [safari])
        let safariID = try #require(model.openTabs.first { $0.title == "s" }?.id)
        let id = try #require(model.openTabs.first { $0.title == "a" }?.id)

        await model.closeTabs(ids: [id])

        #expect(await fake.closed.map(\.title) == ["a"])
        #expect(await fake.reads.allSatisfy { $0 == [.chromium] })
        #expect(model.openTabs.map(\.title).sorted() == ["b", "s"])
        #expect(model.openTabs.first { $0.title == "s" }?.id == safariID)
    }
}
