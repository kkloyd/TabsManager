import AppKit
import TabsManagerCore

/// Saving, closing, restoring and deleting. Every change registers an undo step.
extension AppModel {
    func saveSelectedSnapshot() async {
        await saveSnapshot(ids: selectedOpenTabIDs)
    }

    func saveSnapshot(ids: Set<OpenTab.ID>) async {
        let tabs = openTabs.filter { ids.contains($0.id) }
        await saveSnapshot(of: tabs, closeAfterSaving: false)
    }

    /// Saves, then closes. Returns false when nothing was closed.
    @discardableResult
    func hibernate(ids: Set<OpenTab.ID>) async -> Bool {
        guard let tabs = await tabsForClosing(ids) else { return false }
        return await saveSnapshot(of: tabs, closeAfterSaving: true)
    }

    func saveWindow(_ key: BrowserWindowKey) async {
        let windowTabs = openTabs.filter {
            $0.browser == key.browser && $0.windowIndex == key.windowIndex
        }
        await saveSnapshot(of: windowTabs, closeAfterSaving: false)
    }

    /// Closing goes by window and tab position, which can change at any moment. So scan
    /// again right before closing, and close nothing if any chosen tab can no longer be
    /// identified (closed, navigated, or a Safari tab whose URL is no longer unique).
    private func tabsForClosing(_ ids: Set<OpenTab.ID>) async -> [OpenTab]? {
        guard !ids.isEmpty else { return nil }
        while isRefreshing {
            try? await Task.sleep(for: .milliseconds(50))
        }
        let browsers = Set(openTabs.filter { ids.contains($0.id) }.map(\.browser))
        await refreshTabs(only: browsers)
        let tabs = openTabs.filter { ids.contains($0.id) }
        guard tabs.count == ids.count else {
            let missing = ids.count - tabs.count
            alert = AppAlert(
                title: "Nothing was closed",
                message: "\(countLabel(missing, "tab")) changed or closed since the list was read. Check the list and try again."
            )
            return nil
        }
        return tabs
    }

    /// Returns false when nothing was saved, or when closing left tabs open.
    @discardableResult
    private func saveSnapshot(
        of selectedTabs: [OpenTab],
        closeAfterSaving: Bool
    ) async -> Bool {
        guard !selectedTabs.isEmpty else { return false }
        // Never write over an archive that has not been read (loadArchive reports why).
        guard await ensureArchiveLoaded() else { return false }

        let snapshotID = UUID()
        let archivedAt = Date.now
        let newArchiveTabs = selectedTabs.map {
            ArchivedTab(openTab: $0, archivedAt: archivedAt, snapshotID: snapshotID)
        }
        let previousArchiveTabs = archivedTabs
        let replacedCount = archivedTabs.count { archivedTab in
            selectedTabs.contains { archivedTab.matches($0) }
        }
        let retainedTabs = archivedTabs.filter { archivedTab in
            !selectedTabs.contains { archivedTab.matches($0) }
        }
        archivedTabs = newArchiveTabs + retainedTabs
        let addedIDs = Set(newArchiveTabs.map(\.id))
        let retainedIDs = Set(retainedTabs.map(\.id))
        let replacedRecords = previousArchiveTabs.filter { !retainedIDs.contains($0.id) }

        do {
            try await repository.save(archivedTabs)
            let addedCount = newArchiveTabs.count - replacedCount
            if closeAfterSaving {
                let selectedIDs = Set(selectedTabs.map(\.id))
                let entireWindows = Set(
                    Dictionary(grouping: openTabs) {
                        BrowserWindowReference(
                            browser: $0.browser,
                            windowIndex: $0.windowIndex
                        )
                    }
                    .compactMap { window, tabs in
                        tabs.allSatisfy { selectedIDs.contains($0.id) } ? window : nil
                    }
                )
                let warnings = await automation.close(
                    selectedTabs,
                    closingEntireWindows: entireWindows
                )
                selectedOpenTabIDs.subtract(selectedTabs.map(\.id))

                if warnings.isEmpty {
                    let closedTabIDs = Set(selectedTabs.map(\.id))
                    openTabs.removeAll { closedTabIDs.contains($0.id) }
                    try? await Task.sleep(for: .milliseconds(300))
                    await refreshTabs(only: Set(selectedTabs.map(\.browser)), preserveExistingIfEmpty: !openTabs.isEmpty)
                    statusMessage = "Hibernated \(selectedTabs.count) tabs"
                    registerUndo(
                        "Hibernate \(countLabel(selectedTabs.count, "Tab"))", reopening: selectedTabs.count
                    ) { model in
                        // Keep the saved records unless every tab reopened.
                        if await model.reopen(selectedTabs) {
                            await model.revertArchive(removing: addedIDs, restoring: replacedRecords)
                        }
                    }
                } else {
                    await refreshTabs(only: Set(selectedTabs.map(\.browser)), preserveExistingIfEmpty: true)
                    alert = AppAlert(
                        title: "Some tabs stayed open",
                        message: warnings.joined(separator: "\n")
                    )
                    return false
                }
            } else {
                statusMessage = "Saved \(addedCount) new tabs and updated \(replacedCount). No browser tabs were closed."
                selectedOpenTabIDs.subtract(selectedTabs.map(\.id))
                registerUndo("Save \(countLabel(selectedTabs.count, "Tab"))") { model in
                    await model.revertArchive(removing: addedIDs, restoring: replacedRecords)
                }
            }
            return true
        } catch {
            archivedTabs = previousArchiveTabs
            show(error: error, title: "Could not save snapshot")
            return false
        }
    }

    func restoreSelectedTabs() async {
        await restore(ids: selectedArchivedTabIDs)
    }

    /// Browsers among these records' that are not running, so opening would launch them.
    func browsersToLaunch(_ tabs: [ArchivedTab]) -> [BrowserID] {
        let running = runningBundleIDs()
        return Set(tabs.map(\.browser))
            .filter { running.isDisjoint(with: $0.bundleIdentifiers) }
            .sorted { $0.displayName < $1.displayName }
    }

    /// Opens the records; asks first when that would launch a browser.
    func restore(ids: Set<ArchivedTab.ID>) async {
        let tabs = archivedTabs.filter { ids.contains($0.id) }
        guard !tabs.isEmpty else { return }
        let launching = browsersToLaunch(tabs)
        guard launching.isEmpty else {
            pendingConfirmation = .launchBrowsers(
                names: launching.map(\.displayName), tabCount: tabs.count,
                operation: { model in await model.performRestore(tabs, ids: ids) }
            )
            return
        }
        await performRestore(tabs, ids: ids)
    }

    private func performRestore(_ tabs: [ArchivedTab], ids: Set<ArchivedTab.ID>) async {
        guard let warnings = await openInBrowsers(tabs) else { return }
        selectedArchivedTabIDs.subtract(ids)
        if warnings.isEmpty {
            statusMessage = "Opened \(tabs.count) archived tabs"
        } else {
            statusMessage = "Some archived tabs could not be opened"
            alert = AppAlert(title: "Some tabs could not be restored", message: warnings.joined(separator: "\n"))
        }
    }

    /// One restore at a time: a second click while a browser launches would open the tabs
    /// twice or fail as "not connected". Nil when another restore is still running.
    private func openInBrowsers(_ tabs: [ArchivedTab]) async -> [String]? {
        guard !isRestoring else { return nil }
        isRestoring = true
        defer { isRestoring = false }
        let launching = browsersToLaunch(tabs)
        statusMessage = launching.isEmpty
            ? "Opening \(countLabel(tabs.count, "Tab"))…"
            : "Launching \(launching.map(\.displayName).joined(separator: ", "))…"
        return await automation.restore(tabs)
    }

    func openAndRemove(ids: Set<ArchivedTab.ID>) async {
        await openAndRemove(archivedTabs.filter { ids.contains($0.id) })
    }

    func openAndRemoveWindow(_ group: ArchivedWindowGroup) async {
        await openAndRemove(group.tabs)
    }

    private func openAndRemove(_ tabs: [ArchivedTab]) async {
        guard !tabs.isEmpty, let warnings = await openInBrowsers(tabs) else { return }
        guard warnings.isEmpty else {
            statusMessage = "Archive records were kept"
            alert = AppAlert(
                title: "Archive records were kept",
                message: "Some tabs could not be opened, so none of the selected records were removed.\n\n\(warnings.joined(separator: "\n"))"
            )
            return
        }

        let previousTabs = archivedTabs
        let openedTabIDs = Set(tabs.map(\.id))
        archivedTabs.removeAll { openedTabIDs.contains($0.id) }

        do {
            try await repository.save(archivedTabs)
            selectedArchivedTabIDs.subtract(openedTabIDs)
            statusMessage = "Opened and removed \(tabs.count) archived tabs"
            let removed = previousTabs.filter { openedTabIDs.contains($0.id) }
            registerUndo("Open & Remove \(countLabel(removed.count, "Record"))") { model in
                // The opened browser tabs are left alone; only the records come back.
                await model.revertArchive(removing: [], restoring: removed)
            }
        } catch {
            archivedTabs = previousTabs
            show(
                error: error,
                title: "Tabs opened, but archive records were kept"
            )
        }
    }

    /// Closes tabs in the browser without saving them.
    func closeTabs(ids: Set<OpenTab.ID>) async {
        guard let selectedTabs = await tabsForClosing(ids) else { return }

        let selectedIDs = Set(selectedTabs.map(\.id))
        let entireWindows = Set(
            Dictionary(grouping: openTabs) {
                BrowserWindowReference(
                    browser: $0.browser,
                    windowIndex: $0.windowIndex
                )
            }
            .compactMap { window, tabs in
                tabs.allSatisfy { selectedIDs.contains($0.id) } ? window : nil
            }
        )
        let warnings = await automation.close(
            selectedTabs,
            closingEntireWindows: entireWindows
        )
        selectedOpenTabIDs.subtract(selectedTabs.map(\.id))

        if warnings.isEmpty {
            let closedTabIDs = Set(selectedTabs.map(\.id))
            openTabs.removeAll { closedTabIDs.contains($0.id) }
            try? await Task.sleep(for: .milliseconds(300))
            await refreshTabs(only: Set(selectedTabs.map(\.browser)), preserveExistingIfEmpty: !openTabs.isEmpty)
            statusMessage = "Closed \(selectedTabs.count) tabs in the browser"
            registerUndo("Close \(countLabel(selectedTabs.count, "Tab"))", reopening: selectedTabs.count) { model in
                _ = await model.reopen(selectedTabs)
            }
        } else {
            await refreshTabs(only: Set(selectedTabs.map(\.browser)), preserveExistingIfEmpty: true)
            alert = AppAlert(
                title: "Some tabs stayed open",
                message: warnings.joined(separator: "\n")
            )
        }
    }

    func deleteSelectedArchiveTabs() async {
        await deleteArchiveRecords(ids: selectedArchivedTabIDs)
    }

    func deleteArchiveRecords(ids: Set<ArchivedTab.ID>) async {
        let previousTabs = archivedTabs
        archivedTabs.removeAll { ids.contains($0.id) }

        do {
            try await repository.save(archivedTabs)
            selectedArchivedTabIDs.subtract(ids)
            statusMessage = "Removed selected archive records"
            let removed = previousTabs.filter { ids.contains($0.id) }
            if !removed.isEmpty {
                registerUndo("Delete \(countLabel(removed.count, "Record"))") { model in
                    await model.revertArchive(removing: [], restoring: removed)
                }
            }
        } catch {
            archivedTabs = previousTabs
            show(error: error, title: "Could not update the archive")
        }
    }
}
