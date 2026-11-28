import AppKit
import Observation
import SwiftUI
import TabsManagerCore

/// The app's state. This file holds the state, search and grouping; the actions live in
/// extensions: +Browsers (read, show, Velja), +Selection, +Archive (save, close, restore,
/// delete), +Undo and +Confirmations. State the extensions write has an internal setter;
/// views read it and change it only through model methods.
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

    var openTabs: [OpenTab] = [] {
        didSet {
            if openTabs != oldValue { rebuildOpenGroups() }
        }
    }
    var archivedTabs: [ArchivedTab] = [] {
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
    var runningBrowsers: [BrowserID] = []
    /// Browsers whose extension is connected (shown in Settings).
    var bridgeConnected: Set<BrowserID> = []
    var scanWarnings: [String] = []
    var isRefreshing = false
    var isOpeningWithVelja = false
    var isShowingTab = false
    /// A restore is under way; launching a browser can take up to 20 seconds.
    var isRestoring = false
    var statusMessage = "Ready"
    /// False until the archive was read. Saving before that would overwrite it.
    @ObservationIgnored private(set) var isArchiveLoaded = false

    let automation: any BrowserAutomating
    let repository: ArchiveRepository
    /// Bundle IDs of running apps; replaceable so tests can pretend browsers run.
    let runningBundleIDs: @MainActor () -> Set<String>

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

    func requestListFocus() {
        listFocusRequest += 1
    }

    func start() async {
        await loadArchive()
        await refreshTabs()
    }

    func countLabel(_ count: Int, _ noun: String) -> String {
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

    func show(error: Error, title: String) {
        alert = AppAlert(title: title, message: error.localizedDescription)
    }
}
