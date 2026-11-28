import SwiftUI
import TabsManagerCore

struct ArchivedTabsContent: View {
    @Bindable var model: AppModel
    @FocusState private var listFocused: Bool

    var body: some View {
        ScrollViewReader { proxy in
            List(selection: $model.selectedArchivedTabIDs) {
                ForEach(model.archivedWindowGroups) { group in
                    Section {
                        ForEach(group.tabs) { tab in
                            ArchivedTabRow(
                                tab: tab,
                                isSelected: model.selectedArchivedTabIDs.contains(tab.id),
                                toggleSelection: { model.toggleArchivedTab(tab.id) },
                                copyURL: { model.copyURL(tab.url) },
                                openWithVelja: { Task { await model.openWithVelja([tab.url]) } }
                            )
                            .equatable()
                            .tag(tab.id)
                        }
                    } header: {
                        ArchivedWindowHeader(
                            group: group,
                            selectWindow: { model.selectArchivedWindow(group) },
                            openAndRemoveWindow: { model.requestOpenAndRemoveWindow(group) },
                            deleteWindow: { model.requestDeleteWindow(group) }
                        )
                    }
                }
            }
            .listStyle(.inset)
            .focused($listFocused)
            .onChange(of: model.listFocusRequest) { listFocused = true }
            .onCopyCommand {
                let urls = model.selectedArchivedURLs
                guard !urls.isEmpty else { return [] }
                let text = urls.map(\.absoluteString).joined(separator: "\n")
                return [NSItemProvider(object: text as NSString)]
            }
            .onExitCommand { model.clearArchivedSelection() }
            .contextMenu(forSelectionType: ArchivedTab.ID.self) { ids in
                rowMenu(for: ids)
            } primaryAction: { ids in
                // Return or double-click: restore the chosen records.
                Task { await model.restore(ids: ids) }
            }
            .onChange(of: model.archivedSearchText) {
                if let firstGroup = model.archivedWindowGroups.first {
                    proxy.scrollTo(firstGroup.id, anchor: .top)
                }
            }
            .overlay {
                if model.archivedTabs.isEmpty {
                    ContentUnavailableView(
                        "No saved tabs", systemImage: "archivebox",
                        description: Text("Select open tabs and save a snapshot to see them here.")
                    )
                } else if model.filteredArchivedTabs.isEmpty {
                    ContentUnavailableView.search
                }
            }
        }
    }

    @ViewBuilder
    private func rowMenu(for ids: Set<ArchivedTab.ID>) -> some View {
        if !ids.isEmpty {
            Button("Restore", systemImage: "arrow.up.forward.app") {
                Task { await model.restore(ids: ids) }
            }
            Divider()
            Button(ids.count == 1 ? "Copy URL" : "Copy URLs", systemImage: "doc.on.doc") {
                model.copyURLs(model.archivedURLs(for: ids))
            }
            Button("Open with Velja", systemImage: "globe") {
                Task { await model.openWithVelja(model.archivedURLs(for: ids)) }
            }
            Divider()
            Button("Open & Remove…", systemImage: "arrow.up.forward.app.fill") {
                model.requestOpenAndRemove(ids: ids)
            }
            Button("Delete Records…", systemImage: "trash") {
                model.requestDeleteRecords(ids: ids)
            }
        }
    }
}
