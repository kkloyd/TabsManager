import SwiftUI

struct ArchivedTabsHeader: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: Design.compactSpacing / 2) {
                Text("Saved tabs")
                    .font(.title2)
                    .bold()
                Text("Open only what you need")
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Select All", action: model.selectAllArchivedTabs)
                .disabled(model.filteredArchivedTabs.isEmpty)
                .help("Select All")
            Button("Clear", action: model.clearArchivedSelection)
                .disabled(model.selectedArchivedCount == 0)
                .help("Clear Selection")

            Text(countSummary)
                .foregroundStyle(.secondary)
        }
    }

    private var countSummary: String {
        if model.isFilteringArchived {
            "\(model.selectedArchivedCount) selected · \(model.filteredArchivedTabs.count) of \(model.archivedTabs.count) shown"
        } else {
            "\(model.selectedArchivedCount) selected · \(model.archivedTabs.count) saved"
        }
    }
}
