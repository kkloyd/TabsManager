import Foundation
import Observation

@MainActor
@Observable
final class QuickSwitcherState {
    private(set) var mode: QuickSwitcherMode = .open
    var query = "" {
        didSet {
            if query != oldValue { reload(keepingSelection: false) }
        }
    }
    private(set) var results: [QuickSwitcherItem] = []
    var selectedID: UUID?
    /// Short confirmation such as "Saved".
    var flash: String?
    /// True while an action runs, so a second keypress cannot act on moving tabs.
    var isBusy = false

    @ObservationIgnored private let model: AppModel

    init(model: AppModel) {
        self.model = model
    }

    var selected: QuickSwitcherItem? {
        results.first { $0.id == selectedID }
    }

    func reset() {
        mode = .open
        flash = nil
        query = ""
        reload(keepingSelection: false)
    }

    func toggleMode() {
        mode = mode == .open ? .shelf : .open
        reload(keepingSelection: false)
    }

    func reload(keepingSelection: Bool = true) {
        results = switch mode {
        case .open:
            QuickSwitcherResults.open(
                model.openTabs, query: query,
                entries: model.openSearchIndex, duplicateURLs: model.openDuplicateURLs
            )
        case .shelf:
            QuickSwitcherResults.shelf(
                model.archivedTabs, query: query,
                entries: model.archivedSearchIndex, duplicateURLs: model.archivedDuplicateURLs
            )
        }
        selectedID = QuickSwitcherResults.selection(
            keeping: keepingSelection ? selectedID : nil, in: results
        )
    }

    func move(by offset: Int) {
        guard !results.isEmpty else { return }
        let current = results.firstIndex { $0.id == selectedID } ?? 0
        selectedID = results[min(max(current + offset, 0), results.count - 1)].id
    }
}
