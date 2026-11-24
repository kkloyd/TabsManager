import SwiftUI
import TabShelfCore

struct ActiveTabsContent: View {
    @Bindable var model: AppModel
    let requestHibernate: () -> Void
    let requestClose: () -> Void
    @FocusState private var listFocused: Bool

    var body: some View {
        if model.openTabs.isEmpty {
            if model.isRefreshing {
                ProgressView("Reading open tabs…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView(
                    model.runningBrowsers.isEmpty ? "No supported browser is running" : "No tabs found",
                    systemImage: "safari",
                    description: Text(
                        "Open a supported browser and allow Automation access if macOS asks, then refresh.")
                )
            }
        } else {
            ScrollViewReader { proxy in
                List(selection: $model.selectedOpenTabIDs) {
                    ForEach(model.openWindowGroups) { group in
                        Section {
                            ForEach(group.tabs) { tab in
                                ActiveTabRow(
                                    tab: tab,
                                    isSelected: model.selectedOpenTabIDs.contains(tab.id),
                                    toggleSelection: { model.toggleOpenTab(tab.id) },
                                    showTab: { Task { await model.showTab(tab) } },
                                    copyURL: { model.copyURL(tab.url) },
                                    openWithVelja: { Task { await model.openWithVelja([tab.url]) } }
                                )
                                .equatable()
                                .tag(tab.id)
                            }
                        } header: {
                            OpenWindowHeader(
                                group: group,
                                selectWindow: { model.selectOpenWindow(group.key) },
                                saveWindow: { Task { await model.saveWindow(group.key) } },
                                hibernateWindow: { Task { await model.hibernateWindow(group.key) } },
                                totalTabCount: group.totalTabCount
                            )
                        }
                    }
                }
                .listStyle(.inset)
                .focused($listFocused)
                .onChange(of: model.listFocusRequest) { listFocused = true }
                .onCopyCommand {
                    let urls = model.selectedOpenURLs
                    guard !urls.isEmpty else { return [] }
                    let text = urls.map(\.absoluteString).joined(separator: "\n")
                    return [NSItemProvider(object: text as NSString)]
                }
                .onExitCommand { model.clearOpenSelection() }
                .contextMenu(forSelectionType: OpenTab.ID.self) { ids in
                    rowMenu(for: ids)
                } primaryAction: { ids in
                    // Return or double-click: show the tab when exactly one is chosen.
                    if ids.count == 1, let id = ids.first, let tab = model.openTab(id: id) {
                        Task { await model.showTab(tab) }
                    }
                }
                .onChange(of: model.openSearchText) {
                    if let firstGroup = model.openWindowGroups.first {
                        proxy.scrollTo(firstGroup.id, anchor: .top)
                    }
                }
                .overlay {
                    if model.filteredOpenTabs.isEmpty {
                        ContentUnavailableView.search
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func rowMenu(for ids: Set<OpenTab.ID>) -> some View {
        if !ids.isEmpty {
            if ids.count == 1, let id = ids.first, let tab = model.openTab(id: id) {
                Button("Show Tab", systemImage: "arrow.up.forward.app") {
                    Task { await model.showTab(tab) }
                }
                Divider()
            }
            Button(ids.count == 1 ? "Copy URL" : "Copy URLs", systemImage: "doc.on.doc") {
                model.copyURLs(model.openURLs(for: ids))
            }
            Button("Open with Velja", systemImage: "globe") {
                Task { await model.openWithVelja(model.openURLs(for: ids)) }
            }
            Divider()
            Button("Save Snapshot", systemImage: "archivebox") {
                Task { await model.saveSnapshot(ids: ids) }
            }
            Button("Hibernate…", systemImage: "moon.zzz.fill") {
                model.selectedOpenTabIDs = ids
                requestHibernate()
            }
            Button("Close Tabs…", systemImage: "xmark.square") {
                model.selectedOpenTabIDs = ids
                requestClose()
            }
        }
    }
}
