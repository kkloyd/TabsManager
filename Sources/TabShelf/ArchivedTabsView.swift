import SwiftUI
import TabShelfCore

struct ArchivedTabsView: View {
    @Bindable var model: AppModel
    @State private var isConfirmingDelete = false
    @State private var isConfirmingOpenAndRemove = false
    @State private var searchFocusRequest = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            ArchivedTabsHeader(model: model)

            ArchivedTabsContent(
                model: model,
                requestOpenAndRemove: { isConfirmingOpenAndRemove = true },
                requestDelete: { isConfirmingDelete = true }
            )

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
                    .help("Restore Tabs")

                OpenSelectedWithVeljaButton(
                    urls: model.selectedArchivedURLs,
                    isOpening: model.isOpeningWithVelja,
                    openURLs: openWithVelja
                )

                Button("Open & Remove", systemImage: "arrow.up.forward.app.fill") {
                    isConfirmingOpenAndRemove = true
                }
                .disabled(model.selectedArchivedCount == 0)
                .help("Open & Remove")
                .confirmationDialog(
                    "Open and remove selected records?",
                    isPresented: $isConfirmingOpenAndRemove,
                    titleVisibility: .visible
                ) {
                    Button(
                        "Open & Remove \(model.selectedArchivedCount) Records",
                        action: openAndRemove
                    )
                } message: {
                    Text("The records are removed from Tab Shelf only after every selected tab opens successfully.")
                }

                Button("Delete Records", systemImage: "trash", role: .destructive) {
                    isConfirmingDelete = true
                }
                .disabled(model.selectedArchivedCount == 0)
                .help("Delete Records")
                .confirmationDialog(
                    "Delete selected archive records?",
                    isPresented: $isConfirmingDelete,
                    titleVisibility: .visible
                ) {
                    Button("Delete Records", action: deleteRecords)
                } message: {
                    Text("This only removes saved records. It never closes browser tabs.")
                }
            }
        }
    }

    private func restore() {
        Task { await model.restoreSelectedTabs() }
    }

    private func focusSearch() {
        searchFocusRequest += 1
    }

    private func openWithVelja(_ urls: [URL]) {
        Task { await model.openWithVelja(urls) }
    }

    private func openAndRemove() {
        Task { await model.openAndRemoveSelectedTabs() }
    }

    private func deleteRecords() {
        Task { await model.deleteSelectedArchiveTabs() }
    }
}
