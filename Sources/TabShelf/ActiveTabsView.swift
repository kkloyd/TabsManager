import SwiftUI
import TabShelfCore

struct ActiveTabsView: View {
    @Environment(\.controlActiveState) private var controlActiveState
    @Bindable var model: AppModel
    @State private var isConfirmingHibernate = false
    @State private var isConfirmingDelete = false
    @State private var searchFocusRequest = 0
    @AppStorage("hibernateBannerDismissed") private var isBannerDismissed = false

    var body: some View {
        VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            if !isBannerDismissed {
                HibernateBanner(dismiss: { isBannerDismissed = true })
            }

            ActiveTabsHeader(model: model)

            ActiveTabsContent(
                model: model,
                requestHibernate: { isConfirmingHibernate = true },
                requestClose: { isConfirmingDelete = true }
            )

            if !model.scanWarnings.isEmpty {
                ScanWarningsView(warnings: model.scanWarnings)
            }
        }
        .padding(Design.contentPadding)
        .focusedSceneValue(\.focusSearchAction, focusSearch)
        .task(id: controlActiveState, autoRefresh)
        .toolbar {
            ToolbarItem(placement: .principal) {
                SearchToolbarItem(
                    text: $model.openSearchText,
                    prompt: "Search open tabs — b:chrome d:github.com w:2 is:dup",
                    focusRequest: searchFocusRequest,
                    onMoveDown: model.moveFromOpenSearchToList,
                    onSubmit: { Task { await model.showFirstOpenResult() } },
                    onCancel: model.requestListFocus
                )
            }

            ToolbarItemGroup {
                Button("Refresh", systemImage: "arrow.clockwise", action: refresh)
                    .disabled(model.isRefreshing)
                    .help("Refresh Tabs")

                Button("Save Snapshot", systemImage: "archivebox", action: saveSnapshot)
                    .disabled(model.selectedOpenCount == 0)
                    .help("Save Snapshot")

                OpenSelectedWithVeljaButton(
                    urls: model.selectedOpenURLs,
                    isOpening: model.isOpeningWithVelja,
                    openURLs: openWithVelja
                )

                Button("Hibernate", systemImage: "moon.zzz.fill") {
                    isConfirmingHibernate = true
                }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(model.selectedOpenCount == 0)
                    .help("Hibernate Tabs")
                    .confirmationDialog(
                        "Hibernate selected tabs?",
                        isPresented: $isConfirmingHibernate,
                        titleVisibility: .visible
                    ) {
                        Button(
                            "Save and Close \(model.selectedOpenCount) Tabs",
                            action: hibernate
                        )
                    } message: {
                        Text("TabShelf saves the URLs first, then closes the selected browser tabs. Temporary YouTube queues that are not playlists cannot be preserved yet.")
                    }

                Button("Close Tabs", systemImage: "xmark.square", role: .destructive) {
                    isConfirmingDelete = true
                }
                .disabled(model.selectedOpenCount == 0)
                .help("Close selected tabs without saving")
                .confirmationDialog(
                    "Close selected tabs in the browser?",
                    isPresented: $isConfirmingDelete,
                    titleVisibility: .visible
                ) {
                    Button(
                        "Close \(model.selectedOpenCount) Tabs",
                        action: deleteRecords
                    )
                } message: {
                    Text("The selected tabs are closed in the browser without saving them to the shelf.")
                }
            }
        }
    }

    private func refresh() {
        Task { await model.refreshTabs() }
    }

    private func focusSearch() {
        searchFocusRequest += 1
    }

    private func openWithVelja(_ urls: [URL]) {
        Task { await model.openWithVelja(urls) }
    }

    private func autoRefresh() async {
        guard controlActiveState == .key else { return }

        await model.refreshTabs()
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: .seconds(5))
            } catch {
                return
            }
            await model.refreshTabs()
        }
    }

    private func saveSnapshot() {
        Task { await model.saveSelectedSnapshot() }
    }

    private func hibernate() {
        Task { await model.hibernateSelectedTabs() }
    }

    private func deleteRecords() {
        Task { await model.deleteSelectedTabs() }
    }
}
