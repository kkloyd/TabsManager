import Foundation
import Testing
import TabsManagerCore
@testable import TabsManager

/// Opening records in a browser that is not running asks first: launching it can also
/// bring back the browser's whole previous session.
@MainActor
struct LaunchBrowserTests {
    private func makeModel(running: Set<String>) async throws -> (AppModel, FakeAutomation, [ArchivedTab], URL) {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let repository = ArchiveRepository(fileURL: directory.appending(path: "archive.json"))
        let records = [BrowserID.chromium, .safari].enumerated().map { index, browser in
            ArchivedTab(openTab: OpenTab(
                browser: browser, windowIndex: 1, tabIndex: index + 1, title: "t\(index)",
                url: URL(string: "https://example.com/\(index)")!, isActive: false
            ))
        }
        try await repository.save(records)
        let fake = FakeAutomation()
        let model = AppModel(automation: fake, repository: repository, runningBundleIDs: { running })
        await model.loadArchive()
        return (model, fake, records, directory)
    }

    @Test
    func restoreIntoRunningBrowserOpensAtOnce() async throws {
        let (model, fake, records, directory) = try await makeModel(running: ["io.ungoogled-software.ungoogled-chromium"])
        defer { try? FileManager.default.removeItem(at: directory) }
        await model.restore(ids: [records[0].id])
        #expect(model.pendingConfirmation == nil)
        #expect(await fake.restored.map(\.id) == [records[0].id])
    }

    @Test
    func restoreIntoClosedBrowserAsksFirst() async throws {
        let (model, fake, records, directory) = try await makeModel(running: ["org.chromium.Chromium"])
        defer { try? FileManager.default.removeItem(at: directory) }
        await model.restore(ids: Set(records.map(\.id)))
        let pending = try #require(model.pendingConfirmation)
        #expect(pending.title == "Launch Safari?")
        #expect(pending.confirmLabel == "Launch and Open 2 Tabs")
        #expect(await fake.restored.isEmpty)

        await model.confirm(pending)
        #expect(Set(await fake.restored.map(\.id)) == Set(records.map(\.id)))
    }

    @Test
    func openAndRemoveMentionsTheLaunchInItsOwnDialog() async throws {
        let (model, _, records, directory) = try await makeModel(running: [])
        defer { try? FileManager.default.removeItem(at: directory) }
        model.requestOpenAndRemove(ids: [records[0].id])
        let pending = try #require(model.pendingConfirmation)
        #expect(pending.message.contains("Chromium is not running and will be launched"))
    }
}
