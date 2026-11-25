import AppKit
import Carbon.HIToolbox
import Foundation
import Testing
import TabShelfCore
@testable import TabShelf

@MainActor
struct QuickSwitcherTests {
    private func tab(_ id: String, title: String, position: Int, active: Bool = false) -> OpenTab {
        OpenTab(browser: .chromium, windowIndex: 1, tabIndex: position, title: title,
                url: URL(string: "https://example.com/\(id)")!, isActive: active,
                browserWindowID: "w", browserTabID: id)
    }

    private func temporaryRepository() -> (ArchiveRepository, URL) {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        return (ArchiveRepository(fileURL: directory.appending(path: "archive.json")), directory)
    }

    @Test
    func emptyQueryPutsActiveTabsFirstAndQueryRanks() {
        let model = AppModel()
        model.applyOpenSnapshot([
            tab("1", title: "Notes about swift", position: 1),
            tab("2", title: "Inbox", position: 2, active: true),
            tab("3", title: "Swift book", position: 3)
        ])
        let state = QuickSwitcherState(model: model)
        state.reset()
        #expect(state.results.map(\.title) == ["Inbox", "Notes about swift", "Swift book"])
        #expect(state.selected?.title == "Inbox")

        state.query = "swift"
        #expect(state.results.map(\.title) == ["Swift book", "Notes about swift"])
        #expect(state.selected?.title == "Swift book")
    }

    @Test
    func resultsAreCappedAndMovementIsClamped() {
        let model = AppModel()
        model.applyOpenSnapshot((1...80).map { tab("\($0)", title: "Tab \($0)", position: $0) })
        let state = QuickSwitcherState(model: model)
        state.reset()
        #expect(state.results.count == QuickSwitcherResults.limit)
        state.move(by: -1)
        #expect(state.selectedID == state.results.first?.id)
        state.move(by: 500)
        #expect(state.selectedID == state.results.last?.id)
    }

    @Test
    func selectionFollowsItsTabThroughARefresh() {
        let model = AppModel()
        let first = tab("1", title: "One", position: 1)
        let second = tab("2", title: "Two", position: 2)
        model.applyOpenSnapshot([first, second])
        let state = QuickSwitcherState(model: model)
        state.reset()
        state.move(by: 1)
        #expect(state.selected?.title == "Two")

        model.applyOpenSnapshot([tab("2", title: "Two", position: 1), tab("1", title: "One", position: 2)])
        state.reload()
        #expect(state.selected?.title == "Two")

        model.applyOpenSnapshot([tab("1", title: "One", position: 1)])
        state.reload()
        #expect(state.selected?.title == "One")
    }

    @Test
    func shelfModeListsNewestFirstAndTabSwitchesBack() async throws {
        let (repository, directory) = temporaryRepository()
        defer { try? FileManager.default.removeItem(at: directory) }
        try await repository.save([
            ArchivedTab(openTab: tab("old", title: "Old", position: 1), archivedAt: Date(timeIntervalSince1970: 1)),
            ArchivedTab(openTab: tab("new", title: "New", position: 2), archivedAt: Date(timeIntervalSince1970: 2))
        ])
        let model = AppModel(repository: repository)
        await model.loadArchive()
        let state = QuickSwitcherState(model: model)
        state.reset()
        state.toggleMode()
        #expect(state.mode == .shelf)
        #expect(state.results.map(\.title) == ["New", "Old"])
        state.toggleMode()
        #expect(state.mode == .open)
        #expect(state.results.isEmpty)
    }

    @Test
    func keysMapToActionsAndBlockMainWindowShortcuts() {
        func key(_ code: Int, _ flags: NSEvent.ModifierFlags = []) -> QuickSwitcherKey {
            QuickSwitcherKey(keyCode: UInt16(code), modifiers: flags)
        }
        #expect(key(kVK_Escape) == .close)
        #expect(key(kVK_UpArrow, [.numericPad, .function]) == .up)
        #expect(key(kVK_DownArrow, [.numericPad, .function]) == .down)
        #expect(key(kVK_Tab) == .toggleMode)
        #expect(key(kVK_Return) == .primary)
        #expect(key(kVK_Return, .command) == .secondary)
        #expect(key(kVK_Return, .option) == .tertiary)
        #expect(key(kVK_Return, [.command, .option]) == .ignore)
        #expect(key(kVK_ANSI_C, [.command, .shift]) == .copyURL)
        #expect(key(kVK_ANSI_C, .command) == .typing)
        #expect(key(kVK_Delete, .command) == .typing)
        #expect(key(kVK_ANSI_S, .command) == .ignore)
        #expect(key(kVK_ANSI_H, [.command, .shift]) == .ignore)
        #expect(key(kVK_ANSI_A) == .typing)
    }

    @Test
    func hotKeyPresets() {
        #expect(HotKeyPreset.optionSpace.combo == HotKeyCombo(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey)))
        #expect(HotKeyPreset.controlOptionSpace.combo?.modifiers == UInt32(controlKey | optionKey))
        #expect(HotKeyPreset.optionCommandT.combo?.keyCode == UInt32(kVK_ANSI_T))
        #expect(HotKeyPreset.off.combo == nil)
    }

    @Test
    func hibernateDoesNothingWhenTheTabIsGoneAfterRescan() async {
        let (repository, directory) = temporaryRepository()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(repository: repository)
        model.applyOpenSnapshot([tab("1", title: "Closing", position: 1)])
        let id = model.openTabs[0].id

        // The rescan finds only some other tab where this one used to be.
        let hibernated = await model.hibernateAfterRefresh(id: id) {
            model.applyOpenSnapshot([tab("2", title: "Different", position: 1)])
        }
        #expect(!hibernated)
        #expect(model.archivedTabs.isEmpty)
        #expect(model.openTabs.map(\.title) == ["Different"])
    }

    @Test
    func savingBeforeTheArchiveWasReadKeepsExistingRecords() async throws {
        let (repository, directory) = temporaryRepository()
        defer { try? FileManager.default.removeItem(at: directory) }
        try await repository.save([ArchivedTab(openTab: tab("old", title: "Old", position: 1))])
        let model = AppModel(repository: repository) // never explicitly loaded
        model.applyOpenSnapshot([tab("new", title: "New", position: 2)])

        await model.saveSnapshot(ids: [model.openTabs[0].id])

        #expect(Set(try await repository.load().map(\.title)) == ["Old", "New"])
    }

    @Test
    func unreadableArchiveIsNeverOverwritten() async throws {
        let (repository, directory) = temporaryRepository()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "archive.json")
        try Data("not json".utf8).write(to: file)
        let model = AppModel(repository: repository)
        model.applyOpenSnapshot([tab("new", title: "New", position: 1)])

        await model.saveSnapshot(ids: [model.openTabs[0].id])

        #expect(try Data(contentsOf: file) == Data("not json".utf8))
        #expect(model.alert != nil)
    }
}
