import SwiftUI
import TabShelfCore

struct ActiveTabsView: View {
    @Environment(\.controlActiveState) private var controlActiveState
    @Bindable var model: AppModel
    @State private var searchFocusRequest = 0
    @AppStorage("hibernateBannerDismissed") private var isBannerDismissed = false

    var body: some View {
        VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            if !isBannerDismissed {
                HibernateBanner(dismiss: { isBannerDismissed = true })
            }

            ActiveTabsHeader(model: model)

            ActiveTabsContent(model: model)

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
                    .help("Refresh Tabs (⌘R)")

                Button("Save Snapshot", systemImage: "archivebox", action: saveSnapshot)
                    .disabled(model.selectedOpenCount == 0)
                    .help("Save Snapshot (⌘S)")

                OpenSelectedWithVeljaButton(
                    urls: model.selectedOpenURLs,
                    isOpening: model.isOpeningWithVelja,
                    request: model.requestOpenWithVeljaSelected
                )

                Button("Hibernate", systemImage: "moon.zzz.fill", action: model.requestHibernateSelected)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(model.selectedOpenCount == 0)
                    .help("Hibernate Tabs (⇧⌘H)")

                Button(
                    "Close Tabs", systemImage: "xmark.square", role: .destructive,
                    action: model.requestCloseSelected
                )
                .disabled(model.selectedOpenCount == 0)
                .help("Close selected tabs without saving (⌘⌫)")
            }
        }
    }

    private func refresh() {
        Task { await model.refreshTabs() }
    }

    private func focusSearch() {
        searchFocusRequest += 1
    }


    private func autoRefresh() async {
        guard controlActiveState == .key else { return }

        await model.refreshTabs()
        while !Task.isCancelled {
            do {
                let seconds = UserDefaults.standard.object(forKey: SettingsKey.autoRefreshSeconds) as? Int
                    ?? SettingsKey.defaultAutoRefreshSeconds
                try await Task.sleep(for: .seconds(max(seconds, 3)))
            } catch {
                return
            }
            await model.refreshTabs()
        }
    }

    private func saveSnapshot() {
        Task { await model.saveSelectedSnapshot() }
    }


}
