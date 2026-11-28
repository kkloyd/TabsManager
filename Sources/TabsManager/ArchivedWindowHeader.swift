import SwiftUI

struct ArchivedWindowHeader: View {
    let group: ArchivedWindowGroup
    let selectWindow: () -> Void
    let openAndRemoveWindow: () -> Void
    let deleteWindow: () -> Void

    var body: some View {
        HStack(spacing: Design.standardSpacing) {
            Label(group.title, systemImage: "macwindow")
                .bold()

            Text("^[\(group.tabs.count) tab](inflect: true)")
                .foregroundStyle(.secondary)

            Spacer()

            Button("Select Window", action: selectWindow)
                .help("Select Window")
            Button(
                "Open & Remove Window", systemImage: "arrow.up.forward.app.fill",
                action: openAndRemoveWindow
            )
            .help("Open & Remove Window")
            FilledActionButton(title: "Delete Window", systemImage: "trash.fill", color: .red, action: deleteWindow)
        }
        .textCase(nil)
    }
}
