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

            Button("Background Tabs", action: model.selectBackgroundTabs)
                .help("Background Tabs")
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
