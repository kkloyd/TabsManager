import SwiftUI
import TabShelfCore

struct ArchivedTabsView: View {
    @Bindable var model: AppModel
    @State private var searchFocusRequest = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            ArchivedTabsHeader(model: model)

            ArchivedTabsContent(model: model)
        }
        .padding(Design.contentPadding)
        .focusedSceneValue(\.focusSearchAction, focusSearch)
        .toolbar {
            ToolbarItem(placement: .principal) {
                SearchToolbarItem(
                    text: $model.archivedSearchText,
                    prompt: "Search saved tabs — b:chrome d:github.com w:2 is:dup",
                    focusRequest: searchFocusRequest,
                    onMoveDown: model.moveFromArchivedSearchToList,
                    onSubmit: { Task { await model.restoreFirstArchivedResult() } },
                    onCancel: model.requestListFocus
                )
            }

            ToolbarItemGroup {
                Button("Restore", systemImage: "arrow.up.forward.app", action: restore)
                    .buttonStyle(.borderedProminent)
                    .disabled(model.selectedArchivedCount == 0)
                    .help("Restore Tabs (⌘O)")

                OpenSelectedWithVeljaButton(
                    urls: model.selectedArchivedURLs,
                    isOpening: model.isOpeningWithVelja,
                    request: model.requestOpenWithVeljaSelected
                )

                Button(
                    "Open & Remove", systemImage: "arrow.up.forward.app.fill",
                    action: model.requestOpenAndRemoveSelected
                )
                .disabled(model.selectedArchivedCount == 0)
                .help("Open & Remove (⌥⌘O)")

                Button(
                    "Delete Records", systemImage: "trash", role: .destructive,
                    action: model.requestDeleteRecordsSelected
                )
                .disabled(model.selectedArchivedCount == 0)
                .help("Delete Records (⌘⌫)")
            }
        }
    }

    private func restore() {
        Task { await model.restoreSelectedTabs() }
    }

    private func focusSearch() {
        searchFocusRequest += 1
    }



}
