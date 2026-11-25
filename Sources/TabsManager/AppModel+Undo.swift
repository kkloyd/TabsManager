import Foundation
import TabsManagerCore

/// Undo by difference, plus the confirmation for large reopens.
extension AppModel {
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
    func registerUndo(_ name: String, reopening count: Int = 0, _ operation: @escaping UndoOperation) {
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
}
