import AppKit
import Observation
import SwiftUI
import TabShelfCore

@MainActor
@Observable
final class AppModel {
    var section: AppSection = .active
    var openSearchText = "" {
        didSet {
            guard openSearchText != oldValue else { return }
            openQuery = TabSearchQuery(openSearchText)
            filterOpenGroups()
        }
    }
    var archivedSearchText = "" {
        didSet {
            guard archivedSearchText != oldValue else { return }
            archivedQuery = TabSearchQuery(archivedSearchText)
            filterArchivedGroups()
        }
    }
    var selectedOpenTabIDs: Set<OpenTab.ID> = []
    var selectedArchivedTabIDs: Set<ArchivedTab.ID> = []
    var alert: AppAlert?
    var pendingConfirmation: PendingConfirmation?
    /// The window's undo manager, supplied by the root view.
    @ObservationIgnored weak var undoManager: UndoManager?
    var openGrouping: OpenGrouping = OpenGrouping(
        rawValue: UserDefaults.standard.string(forKey: "openGrouping") ?? ""
    ) ?? .window {
        didSet { UserDefaults.standard.set(openGrouping.rawValue, forKey: "openGrouping") }
    }
    /// Bumped to ask the visible list to take keyboard focus (e.g. from the search field).
    private(set) var listFocusRequest = 0

    private(set) var openTabs: [OpenTab] = [] {
        didSet {
            if openTabs != oldValue { rebuildOpenGroups() }
        }
    }
    private(set) var archivedTabs: [ArchivedTab] = [] {
        didSet {
            if archivedTabs != oldValue { rebuildArchivedGroups() }
        }
    }
    private(set) var filteredOpenTabs: [OpenTab] = []
    private(set) var filteredArchivedTabs: [ArchivedTab] = []
    private(set) var openWindowGroups: [OpenWindowGroup] = []
    private(set) var openSiteGroups: [OpenSiteGroup] = []
    private(set) var archivedWindowGroups: [ArchivedWindowGroup] = []
    @ObservationIgnored private var allOpenGroups: [OpenWindowGroup] = []
    @ObservationIgnored private var allArchivedGroups: [ArchivedWindowGroup] = []
    @ObservationIgnored private var openQuery = TabSearchQuery()
    @ObservationIgnored private var archivedQuery = TabSearchQuery()
    @ObservationIgnored private(set) var openSearchIndex: [OpenTab.ID: TabSearchIndexEntry] = [:]
    @ObservationIgnored private(set) var archivedSearchIndex: [ArchivedTab.ID: TabSearchIndexEntry] = [:]
    @ObservationIgnored private(set) var openDuplicateURLs: Set<String> = []
    @ObservationIgnored private(set) var archivedDuplicateURLs: Set<String> = []
    private(set) var runningBrowsers: [BrowserDescriptor] = []
    private(set) var scanWarnings: [String] = []
    private(set) var isRefreshing = false
    private(set) var isOpeningWithVelja = false
    private(set) var isShowingTab = false
    private(set) var statusMessage = "Ready"
    /// False until the archive was read. Saving before that would overwrite it.
    @ObservationIgnored private(set) var isArchiveLoaded = false

    private let automation: any BrowserAutomating
    private let repository: ArchiveRepository
    /// Bundle IDs of running apps; replaceable so tests can pretend browsers run.
    private let runningBundleIDs: @MainActor () -> Set<String>

    init(
        automation: any BrowserAutomating = BrowserAutomation(),
        repository: ArchiveRepository = ArchiveRepository(),
        runningBundleIDs: @escaping @MainActor () -> Set<String> = {
            Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        }
    ) {
        self.automation = automation
        self.repository = repository
        self.runningBundleIDs = runningBundleIDs
    }

    private func rebuildOpenGroups() {
        openSearchIndex = Dictionary(
            openTabs.map { ($0.id, TabSearch.entry(for: $0)) },
            uniquingKeysWith: { first, _ in first }
        )
        openDuplicateURLs = DuplicateFinder.duplicateURLs(in: openTabs)
        let groups = Dictionary(grouping: openTabs) {
            BrowserWindowKey(browser: $0.browser, windowIndex: $0.windowIndex)
        }

        allOpenGroups = groups.map { key, tabs in
            OpenWindowGroup(
                key: key, browserWindowID: tabs.first?.browserWindowID,
                tabs: tabs.sorted { $0.tabIndex < $1.tabIndex }, totalTabCount: tabs.count
            )
        }
        .sorted {
            ($0.key.browser.displayName, $0.key.windowIndex)
                < ($1.key.browser.displayName, $1.key.windowIndex)
        }
        filterOpenGroups()
    }

    private func rebuildArchivedGroups() {
        archivedSearchIndex = Dictionary(
            archivedTabs.map { ($0.id, TabSearch.entry(for: $0)) },
            uniquingKeysWith: { first, _ in first }
        )
        archivedDuplicateURLs = DuplicateFinder.duplicateURLs(in: archivedTabs)
        struct GroupKey: Hashable {
            let snapshotID: UUID?
            let browser: BrowserID
            let windowIndex: Int
        }

        let groups = Dictionary(grouping: archivedTabs) {
            GroupKey(
                snapshotID: $0.snapshotID,
                browser: $0.browser,
                windowIndex: $0.originalWindowIndex
            )
        }

        allArchivedGroups = groups.map { key, tabs in
            ArchivedWindowGroup(
                snapshotID: key.snapshotID,
                browser: key.browser,
                windowIndex: key.windowIndex,
                tabs: tabs.sorted { $0.originalTabIndex < $1.originalTabIndex }
            )
        }
        .sorted {
            let leftDate = $0.tabs.first?.archivedAt ?? .distantPast
            let rightDate = $1.tabs.first?.archivedAt ?? .distantPast
            return leftDate == rightDate ? $0.id < $1.id : leftDate > rightDate
        }
        filterArchivedGroups()
    }

    private func filterOpenGroups() {
        let query = openQuery
        openWindowGroups = query.isEmpty ? allOpenGroups : allOpenGroups.compactMap { group in
            let tabs = group.tabs.filter { tab in
                TabSearch.matches(
                    openSearchIndex[tab.id] ?? TabSearch.entry(for: tab),
                    tab: tab, query: query, duplicateURLs: openDuplicateURLs
                )
            }
            guard !tabs.isEmpty else { return nil }
            return OpenWindowGroup(
                key: group.key, browserWindowID: group.browserWindowID,
                tabs: tabs, totalTabCount: group.totalTabCount
            )
        }
        filteredOpenTabs = openWindowGroups.flatMap(\.tabs)
        openSiteGroups = Dictionary(grouping: filteredOpenTabs) { SiteKey.host(for: $0.url) }
            .map { OpenSiteGroup(host: $0.key, tabs: $0.value) }
            .sorted {
                // Biggest sites first; the catch-all "Other" group always last.
                if ($0.host == SiteKey.other) != ($1.host == SiteKey.other) { return $1.host == SiteKey.other }
                return $0.tabs.count == $1.tabs.count ? $0.host < $1.host : $0.tabs.count > $1.tabs.count
            }
    }

    private func filterArchivedGroups() {
        let query = archivedQuery
        archivedWindowGroups = query.isEmpty ? allArchivedGroups : allArchivedGroups.compactMap { group in
            let tabs = group.tabs.filter { tab in
                TabSearch.matches(
                    archivedSearchIndex[tab.id] ?? TabSearch.entry(for: tab),
                    tab: tab, query: query, duplicateURLs: archivedDuplicateURLs
                )
            }
            guard !tabs.isEmpty else { return nil }
            return ArchivedWindowGroup(
                snapshotID: group.snapshotID, browser: group.browser,
                windowIndex: group.windowIndex, tabs: tabs
            )
        }
        filteredArchivedTabs = archivedWindowGroups.flatMap(\.tabs)
    }

    /// True when the search box holds a real query (not just whitespace).
    var isFilteringOpen: Bool {
        !openSearchText.trimmingCharacters(in: .whitespaces).isEmpty
    }
    var isFilteringArchived: Bool {
        !archivedSearchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var selectedOpenCount: Int { selectedOpenTabIDs.count }
    var selectedArchivedCount: Int { selectedArchivedTabIDs.count }

    var selectedOpenURLs: [URL] {
        openTabs.filter { selectedOpenTabIDs.contains($0.id) }.map(\.url)
    }

    var selectedArchivedURLs: [URL] {
        archivedTabs.filter { selectedArchivedTabIDs.contains($0.id) }.map(\.url)
    }

    func copyURL(_ url: URL) {
        copyURLs([url])
    }

    func copyURLs(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.setString(
            urls.map(\.absoluteString).joined(separator: "\n"), forType: .string
        ) {
            statusMessage = urls.count == 1 ? "Copied URL" : "Copied \(urls.count) URLs"
        } else {
            alert = AppAlert(title: "Could not copy URL", message: "The clipboard could not be updated. Please try again.")
        }
    }

    func requestListFocus() {
        listFocusRequest += 1
    }

    func openTab(id: OpenTab.ID) -> OpenTab? {
        openTabs.first { $0.id == id }
    }

    func openURLs(for ids: Set<OpenTab.ID>) -> [URL] {
        openTabs.filter { ids.contains($0.id) }.map(\.url)
    }

    func archivedURLs(for ids: Set<ArchivedTab.ID>) -> [URL] {
        archivedTabs.filter { ids.contains($0.id) }.map(\.url)
    }

    /// Search ↓: select the first result when nothing is selected, then focus the list.
    func moveFromOpenSearchToList() {
        if selectedOpenTabIDs.isEmpty, let first = filteredOpenTabs.first {
            selectedOpenTabIDs = [first.id]
        }
        requestListFocus()
    }

    func moveFromArchivedSearchToList() {
        if selectedArchivedTabIDs.isEmpty, let first = filteredArchivedTabs.first {
            selectedArchivedTabIDs = [first.id]
        }
        requestListFocus()
    }

    /// Search Return: show the top open-tab result.
    func showFirstOpenResult() async {
        guard let first = filteredOpenTabs.first else { return }
        await showTab(first)
    }

    /// Search Return: restore the top archived result.
    func restoreFirstArchivedResult() async {
        guard let first = filteredArchivedTabs.first else { return }
        await restore(ids: [first.id])
    }

    func showTab(_ tab: OpenTab) async {
        guard !isShowingTab else { return }
        isShowingTab = true
        defer { isShowingTab = false }

        do {
            try await automation.activate(tab)
            statusMessage = "Showing tab in \(tab.browser.displayName)"
        } catch {
            let failure = error as? TabActivationFailure
            alert = AppAlert(
                title: "Could not show tab", message: error.localizedDescription,
                diagnosticURL: failure?.diagnosticURL,
                settingsURL: failure?.needsAccessibility == true
                    ? URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") : nil
            )
        }
    }

    func openWithVelja(_ urls: [URL]) async {
        guard !urls.isEmpty, !isOpeningWithVelja else { return }
        isOpeningWithVelja = true
        defer { isOpeningWithVelja = false }

        do {
            let request = try VeljaRequest.openURL(for: urls)
            guard let applicationURL = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: VeljaRequest.bundleIdentifier
            ) else {
                alert = AppAlert(
                    title: "Velja not found",
                    message: "Install Velja in Applications and launch it once, then try again. No links were sent."
                )
                return
            }

            _ = try await NSWorkspace.shared.open(
                [request],
                withApplicationAt: applicationURL,
                configuration: NSWorkspace.OpenConfiguration()
            )
            // Handoff does not prove the user picked a browser: never delete archive records.
            statusMessage = "Sent \(urls.count) links to Velja. Choose a browser there."
        } catch {
            show(error: error, title: "Could not open with Velja")
        }
    }

    func start() async {
        await loadArchive()
        await refreshTabs()
    }

    /// Reads open tabs. With `only`, just those browsers are read and the other
    /// browsers' tabs are kept as they were (used around closes, where speed matters).
    func refreshTabs(only browsers: Set<BrowserID>? = nil, preserveExistingIfEmpty: Bool = false) async {
        guard !isRefreshing else { return }

        isRefreshing = true
        defer {
            isRefreshing = false
            if Task.isCancelled && statusMessage == "Reading tabs…" {
                statusMessage = "Found \(openTabs.count) open tabs"
            }
        }
        statusMessage = "Reading tabs…"
        let existingTabs = browsers.map { only in openTabs.filter { only.contains($0.browser) } } ?? openTabs

        let running = runningBundleIDs()
        runningBrowsers = BrowserID.allCases
            .filter { running.contains($0.bundleIdentifier) }
            .map(BrowserDescriptor.init)

        let readableBrowsers = runningBrowsers.filter {
            $0.browser.supportsAppleScriptTabReading && browsers?.contains($0.browser) ?? true
        }
        let result = await automation.readTabs(from: readableBrowsers)
        guard !Task.isCancelled else { return }
        if !(preserveExistingIfEmpty && result.0.isEmpty && !existingTabs.isEmpty) {
            applyOpenSnapshot(result.0, replacing: browsers)
        }
        // A partial read only adds warnings; the full read owns the list.
        guard browsers == nil else {
            scanWarnings += result.1.filter { !scanWarnings.contains($0) }
            statusMessage = "Found \(openTabs.count) open tabs"
            return
        }
        scanWarnings = result.1
        if runningBrowsers.contains(where: { $0.browser == .firefox }) {
            scanWarnings.append(
                "Firefox is running, but reading its tabs requires the planned Firefox bridge."
            )
        }
        statusMessage = "Found \(openTabs.count) open tabs"
    }

    /// `replacing` limits the update to those browsers; nil replaces everything.
    func applyOpenSnapshot(_ tabs: [OpenTab], replacing browsers: Set<BrowserID>? = nil) {
        let previous = browsers.map { only in openTabs.filter { only.contains($0.browser) } } ?? openTabs
        let kept = browsers.map { only in openTabs.filter { !only.contains($0.browser) } } ?? []
        let refreshed = tabs.filter { browsers?.contains($0.browser) ?? true }
        openTabs = (kept + TabIdentity.preservingIDs(in: refreshed, from: previous)).sorted {
            ($0.browser.displayName, $0.windowIndex, $0.tabIndex)
                < ($1.browser.displayName, $1.windowIndex, $1.tabIndex)
        }
        selectedOpenTabIDs = selectedOpenTabIDs.intersection(openTabs.map(\.id))
    }

    func toggleOpenTab(_ id: OpenTab.ID) {
        if selectedOpenTabIDs.contains(id) {
            selectedOpenTabIDs.remove(id)
        } else {
            selectedOpenTabIDs.insert(id)
        }
    }

    func toggleArchivedTab(_ id: ArchivedTab.ID) {
        if selectedArchivedTabIDs.contains(id) {
            selectedArchivedTabIDs.remove(id)
        } else {
            selectedArchivedTabIDs.insert(id)
        }
    }

    func selectAllOpenTabs() {
        selectedOpenTabIDs = Set(filteredOpenTabs.map(\.id))
    }

    func selectBackgroundTabs() {
        selectedOpenTabIDs = Set(filteredOpenTabs.filter { !$0.isActive }.map(\.id))
    }

    /// Selects every extra copy of a duplicated URL among the shown tabs, keeping one of each.
    func selectDuplicateOpenTabs() {
        let extras = DuplicateFinder.extraCopies(in: filteredOpenTabs)
        selectedOpenTabIDs = extras
        statusMessage = extras.isEmpty
            ? "No duplicate tabs found"
            : "Selected \(extras.count) duplicate tabs (one copy of each kept)"
    }

    func selectSite(_ group: OpenSiteGroup) {
        selectedOpenTabIDs.formUnion(group.tabs.map(\.id))
    }

    /// Adds every shown tab on the same website as any of `ids` to the selection.
    func selectSameWebsite(as ids: Set<OpenTab.ID>) {
        let hosts = Set(openTabs.filter { ids.contains($0.id) }.map { SiteKey.host(for: $0.url) })
        guard !hosts.isEmpty else { return }
        selectedOpenTabIDs.formUnion(ids)
        selectedOpenTabIDs.formUnion(
            filteredOpenTabs.filter { hosts.contains(SiteKey.host(for: $0.url)) }.map(\.id)
        )
    }

    func selectOpenWindow(_ key: BrowserWindowKey) {
        let windowTabIDs = filteredOpenTabs
            .filter { $0.browser == key.browser && $0.windowIndex == key.windowIndex }
            .map(\.id)
        selectedOpenTabIDs.formUnion(windowTabIDs)
    }

    func clearOpenSelection() {
        selectedOpenTabIDs.removeAll()
    }

    func selectAllArchivedTabs() {
        selectedArchivedTabIDs = Set(filteredArchivedTabs.map(\.id))
    }

    func clearArchivedSelection() {
        selectedArchivedTabIDs.removeAll()
    }

    func selectArchivedWindow(_ group: ArchivedWindowGroup) {
        selectedArchivedTabIDs.formUnion(group.tabs.map(\.id))
    }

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

    func restore(ids: Set<ArchivedTab.ID>) async {
        let tabs = archivedTabs.filter { ids.contains($0.id) }
        guard !tabs.isEmpty else { return }

        let warnings = await automation.restore(tabs)
        selectedArchivedTabIDs.subtract(ids)
        statusMessage = "Opened \(tabs.count) archived tabs"

        if !warnings.isEmpty {
            alert = AppAlert(title: "Some tabs could not be restored", message: warnings.joined(separator: "\n"))
        }
    }

    func openAndRemove(ids: Set<ArchivedTab.ID>) async {
        await openAndRemove(archivedTabs.filter { ids.contains($0.id) })
    }

    func openAndRemoveWindow(_ group: ArchivedWindowGroup) async {
        await openAndRemove(group.tabs)
    }

    private func openAndRemove(_ tabs: [ArchivedTab]) async {
        guard !tabs.isEmpty else { return }

        let warnings = await automation.restore(tabs)
        guard warnings.isEmpty else {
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

    // MARK: - Undo

    /// Takes one change back out of the archive. Works on the difference, not on a
    /// whole earlier copy, so saves made in the meantime are never overwritten.
    func revertArchive(removing added: Set<ArchivedTab.ID>, restoring removed: [ArchivedTab]) async {
        let previousTabs = archivedTabs
        let kept = archivedTabs.filter { !added.contains($0.id) }
        let keptIDs = Set(kept.map(\.id))
        archivedTabs = (kept + removed.filter { !keptIDs.contains($0.id) })
            .sorted { $0.archivedAt > $1.archivedAt }

        do {
            try await repository.save(archivedTabs)
            statusMessage = "Undone"
        } catch {
            archivedTabs = previousTabs
            show(error: error, title: "Could not undo")
        }
    }

    /// Reopens closed tabs in their browsers (in the front window). False if any failed.
    func reopen(_ tabs: [OpenTab]) async -> Bool {
        let warnings = await automation.restore(tabs.map { ArchivedTab(openTab: $0) })
        guard warnings.isEmpty else {
            alert = AppAlert(title: "Some tabs could not be reopened", message: warnings.joined(separator: "\n"))
            return false
        }
        statusMessage = "Reopened \(countLabel(tabs.count, "tab"))"
        await refreshTabs(preserveExistingIfEmpty: true)
        return true
    }

    /// Undo that would reopen more tabs than this asks first.
    static let undoReopenConfirmationThreshold = 10

    /// Redo is deliberately not registered. `reopening` is how many browser tabs the
    /// undo opens; above the threshold it waits for a confirmation instead of running.
    private func registerUndo(_ name: String, reopening count: Int = 0, _ operation: @escaping UndoOperation) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated {
                if count > Self.undoReopenConfirmationThreshold {
                    target.pendingConfirmation = .undoReopen(name: name, count: count, operation: operation)
                } else {
                    _ = Task { await operation(target) }
                }
            }
        }
        undoManager.setActionName(name)
    }

    /// A cancelled undo goes back on the undo stack, so ⌘Z can offer it again.
    func cancelConfirmation() {
        if case .undoReopen(let name, let count, let operation) = pendingConfirmation {
            registerUndo(name, reopening: count, operation)
        }
        pendingConfirmation = nil
    }

    private func countLabel(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }

    @discardableResult
    func ensureArchiveLoaded() async -> Bool {
        if !isArchiveLoaded { await loadArchive() }
        return isArchiveLoaded
    }

    func loadArchive() async {
        do {
            archivedTabs = try await repository.load().sorted { $0.archivedAt > $1.archivedAt }
            isArchiveLoaded = true
        } catch {
            show(error: error, title: "Could not load the archive")
        }
    }

    private func show(error: Error, title: String) {
        alert = AppAlert(title: title, message: error.localizedDescription)
    }
}

// MARK: - Confirmation requests

extension AppModel {
    func requestHibernate(ids: Set<OpenTab.ID>) {
        guard !ids.isEmpty else { return }
        pendingConfirmation = .hibernate(ids: ids)
    }

    func requestHibernateSelected() { requestHibernate(ids: selectedOpenTabIDs) }

    func requestCloseTabs(ids: Set<OpenTab.ID>) {
        guard !ids.isEmpty else { return }
        pendingConfirmation = .closeTabs(ids: ids)
    }

    func requestCloseSelected() { requestCloseTabs(ids: selectedOpenTabIDs) }

    /// Captures the window's tabs now (including ones hidden by search), so a window
    /// reordered while the dialog is open cannot swap in a different window.
    func requestHibernateWindow(_ key: BrowserWindowKey) {
        let ids = Set(openTabs.filter {
            $0.browser == key.browser && $0.windowIndex == key.windowIndex
        }.map(\.id))
        guard !ids.isEmpty else { return }
        pendingConfirmation = .hibernateWindow(ids: ids)
    }

    func requestDeleteRecords(ids: Set<ArchivedTab.ID>) {
        guard !ids.isEmpty else { return }
        pendingConfirmation = .deleteRecords(ids: ids)
    }

    func requestDeleteRecordsSelected() { requestDeleteRecords(ids: selectedArchivedTabIDs) }

    func requestOpenAndRemove(ids: Set<ArchivedTab.ID>) {
        guard !ids.isEmpty else { return }
        pendingConfirmation = .openAndRemove(ids: ids)
    }

    func requestOpenAndRemoveSelected() { requestOpenAndRemove(ids: selectedArchivedTabIDs) }

    func requestOpenAndRemoveWindow(_ group: ArchivedWindowGroup) {
        guard !group.tabs.isEmpty else { return }
        pendingConfirmation = .openAndRemoveWindow(group)
    }

    /// Batch to Velja always asks first (a single-row action never does).
    func requestOpenWithVelja(urls: [URL]) {
        guard !urls.isEmpty, !isOpeningWithVelja else { return }
        pendingConfirmation = .openWithVelja(urls: urls)
    }

    /// Toolbar and menu entry: the current screen's selection, frozen at request time.
    func requestOpenWithVeljaSelected() {
        requestOpenWithVelja(urls: section == .active ? selectedOpenURLs : selectedArchivedURLs)
    }

    /// Runs the confirmed action on the targets captured in the request.
    func confirm(_ confirmation: PendingConfirmation) async {
        pendingConfirmation = nil
        switch confirmation {
        case .hibernate(let ids): await hibernate(ids: ids)
        case .closeTabs(let ids): await closeTabs(ids: ids)
        case .hibernateWindow(let ids): await hibernate(ids: ids)
        case .deleteRecords(let ids): await deleteArchiveRecords(ids: ids)
        case .openAndRemove(let ids): await openAndRemove(ids: ids)
        case .openAndRemoveWindow(let group): await openAndRemoveWindow(group)
        case .openWithVelja(let urls): await openWithVelja(urls)
        case .undoReopen(_, _, let operation): await operation(self)
        }
    }
}
