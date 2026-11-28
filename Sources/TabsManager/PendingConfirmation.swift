import Foundation
import TabsManagerCore

/// A confirmation waiting for the user. Every destructive or batch action is
/// requested through the model so toolbar buttons, menus, shortcuts and context
/// menus all show the same dialog. The targets are captured when the dialog is
/// requested, so a background refresh cannot change what gets confirmed.
/// An undo step; it runs on the main actor with the model.
typealias UndoOperation = @MainActor (AppModel) async -> Void

enum PendingConfirmation: Identifiable {
    case hibernate(ids: Set<OpenTab.ID>)
    case closeTabs(ids: Set<OpenTab.ID>)
    case hibernateWindow(ids: Set<OpenTab.ID>)
    case closeWindow(ids: Set<OpenTab.ID>)
    case deleteRecords(ids: Set<ArchivedTab.ID>)
    /// `launching`: browsers that are not running and will be started.
    case openAndRemove(ids: Set<ArchivedTab.ID>, launching: [String] = [])
    case openAndRemoveWindow(ArchivedWindowGroup, launching: [String] = [])
    /// Restore into browsers that are not running.
    case launchBrowsers(names: [String], tabCount: Int, operation: UndoOperation)
    case deleteWindow(ArchivedWindowGroup)
    case openWithVelja(urls: [URL])
    /// Undo of Hibernate or Close Tabs that would reopen many tabs.
    case undoReopen(name: String, count: Int, operation: UndoOperation)

    var id: String {
        switch self {
        case .hibernate: "hibernate"
        case .closeTabs: "closeTabs"
        case .hibernateWindow: "hibernateWindow"
        case .closeWindow: "closeWindow"
        case .deleteRecords: "deleteRecords"
        case .openAndRemove: "openAndRemove"
        case .openAndRemoveWindow(let group, _): "openAndRemoveWindow-\(group.id)"
        case .launchBrowsers: "launchBrowsers"
        case .deleteWindow(let group): "deleteWindow-\(group.id)"
        case .openWithVelja: "openWithVelja"
        case .undoReopen: "undoReopen"
        }
    }

    var title: String {
        switch self {
        case .hibernate: "Hibernate selected tabs?"
        case .closeTabs: "Close selected tabs in the browser?"
        case .hibernateWindow: "Hibernate this window?"
        case .closeWindow: "Close this window in the browser?"
        case .deleteRecords: "Delete selected archive records?"
        case .openAndRemove: "Open and remove selected records?"
        case .openAndRemoveWindow: "Open and remove this window?"
        case .launchBrowsers(let names, _, _): "Launch \(Self.list(names))?"
        case .deleteWindow: "Delete this window's records?"
        case .openWithVelja: "Open selected tabs with Velja?"
        case .undoReopen(let name, _, _): "Undo \(name)?"
        }
    }

    var confirmLabel: String {
        switch self {
        case .hibernate(let ids): "Save and Close \(ids.count) Tabs"
        case .closeTabs(let ids): "Close \(ids.count) Tabs"
        case .hibernateWindow(let ids): "Save and Close Window (\(ids.count) Tabs)"
        case .closeWindow(let ids): "Close Window (\(ids.count) Tabs)"
        case .deleteRecords: "Delete Records"
        case .openAndRemove(let ids, _): "Open & Remove \(ids.count) Records"
        case .openAndRemoveWindow(let group, _): "Open & Remove \(group.tabs.count) Records"
        case .launchBrowsers(_, let count, _): "Launch and Open \(count) Tabs"
        case .deleteWindow(let group): "Delete \(group.tabs.count) Records"
        case .openWithVelja(let urls): "Open \(urls.count) Tabs"
        case .undoReopen(_, let count, _): "Reopen \(count) Tabs"
        }
    }

    var message: String {
        switch self {
        case .hibernate:
            "TabsManager saves the URLs first, then closes the selected browser tabs. Temporary YouTube queues that are not playlists cannot be preserved yet."
        case .closeTabs:
            "The selected tabs are closed in the browser without saving them."
        case .hibernateWindow(let ids):
            "TabsManager saves all \(ids.count) tabs in this browser window, including tabs hidden by search, then closes the window."
        case .closeWindow(let ids):
            "All \(ids.count) tabs in this browser window, including tabs hidden by search, are closed without saving them."
        case .deleteRecords:
            "This only removes saved records. It never closes browser tabs."
        case .openAndRemove(_, let launching):
            "The records are removed from Saved only after every selected tab opens successfully."
                + Self.launchNote(launching)
        case .openAndRemoveWindow(_, let launching):
            "The records are removed only after every tab opens successfully." + Self.launchNote(launching)
        case .launchBrowsers(let names, let count, _):
            "\(Self.list(names)) \(names.count == 1 ? "is" : "are") not running. Launching opens these \(count) tabs, and the browser may also reopen the tabs of its last session, which uses memory."
        case .deleteWindow(let group):
            "The \(group.tabs.count) records shown for this window are deleted from Saved. No browser tabs are opened or closed."
        case .openWithVelja(let urls):
            "Choose a browser in Velja for these \(urls.count) links. Original tabs stay open and saved records stay in Saved."
        case .undoReopen(_, let count, _):
            "This opens \(count) tabs in the browser's front window. Cancel keeps the undo available."
        }
    }

    private static func list(_ names: [String]) -> String {
        names.count <= 1 ? names.joined() : names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    private static func launchNote(_ names: [String]) -> String {
        names.isEmpty ? "" : "\n\n\(list(names)) \(names.count == 1 ? "is" : "are") not running and will be launched. It may also reopen the tabs of its last session."
    }
}
