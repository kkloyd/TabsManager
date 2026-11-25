import AppKit
import TabsManagerCore

/// Selection, copying and the search ↔ list hand-off.
extension AppModel {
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
}
