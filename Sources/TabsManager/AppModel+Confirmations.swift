import Foundation
import TabsManagerCore

/// Requests that wait for the shared confirmation dialog, and running them once confirmed.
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
        let ids = windowTabIDs(key)
        guard !ids.isEmpty else { return }
        pendingConfirmation = .hibernateWindow(ids: ids)
    }

    /// Like Hibernate Window, but closes without saving.
    func requestCloseWindow(_ key: BrowserWindowKey) {
        let ids = windowTabIDs(key)
        guard !ids.isEmpty else { return }
        pendingConfirmation = .closeWindow(ids: ids)
    }

    private func windowTabIDs(_ key: BrowserWindowKey) -> Set<OpenTab.ID> {
        Set(openTabs.filter {
            $0.browser == key.browser && $0.windowIndex == key.windowIndex
        }.map(\.id))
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

    func requestDeleteWindow(_ group: ArchivedWindowGroup) {
        guard !group.tabs.isEmpty else { return }
        pendingConfirmation = .deleteWindow(group)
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
        case .closeWindow(let ids): await closeTabs(ids: ids)
        case .deleteRecords(let ids): await deleteArchiveRecords(ids: ids)
        case .openAndRemove(let ids): await openAndRemove(ids: ids)
        case .openAndRemoveWindow(let group): await openAndRemoveWindow(group)
        case .deleteWindow(let group): await deleteArchiveRecords(ids: Set(group.tabs.map(\.id)))
        case .openWithVelja(let urls): await openWithVelja(urls)
        case .undoReopen(_, _, let operation): await operation(self)
        }
    }
}
