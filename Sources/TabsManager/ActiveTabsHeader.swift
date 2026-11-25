import SwiftUI

struct ActiveTabsHeader: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: Design.standardSpacing) {
            VStack(alignment: .leading, spacing: Design.compactSpacing / 2) {
                Text("Choose tabs to put on your shelf")
                    .font(.title2)
                    .bold()
                Text(countSummary)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("Group by", selection: $model.openGrouping) {
                ForEach(OpenGrouping.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .help("Group tabs by window or website (⌥⌘1 / ⌥⌘2)")

            Button("Duplicates", action: model.selectDuplicateOpenTabs)
                .help("Select extra copies of duplicate tabs, keeping one of each (⌘D)")
            Button("Background Tabs", action: model.selectBackgroundTabs)
                .help("Select Background Tabs (⇧⌘B)")
            Button("Select All", action: model.selectAllOpenTabs)
                .help("Select All")
            Button("Clear", action: model.clearOpenSelection)
                .disabled(model.selectedOpenCount == 0)
                .help("Clear Selection")
        }
    }

    private var countSummary: AttributedString {
        var text = AttributedString(localized: "^[\(model.selectedOpenCount) tab](inflect: true) selected")
        if model.isFilteringOpen {
            text += AttributedString(" · \(model.filteredOpenTabs.count) of \(model.openTabs.count) shown")
        }
        return text
    }
}
