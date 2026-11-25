import SwiftUI
import TabsManagerCore

struct SidebarView: View {
    @Bindable var model: AppModel

    var body: some View {
        List(selection: $model.section) {
            Section("Workspace") {
                ForEach(AppSection.allCases) { section in
                    Label(section.title, systemImage: section.systemImage)
                        .badge(badgeCount(for: section))
                        .tag(section)
                }
            }

            Section("Status") {
                Label(model.statusMessage, systemImage: "info.circle")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("TabsManager")
        .navigationSplitViewColumnWidth(min: 210, ideal: 240)
    }

    private func badgeCount(for section: AppSection) -> Int {
        switch section {
        case .active: model.openTabs.count
        case .archived: model.archivedTabs.count
        }
    }
}
