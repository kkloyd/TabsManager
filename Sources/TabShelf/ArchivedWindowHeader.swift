import SwiftUI

struct ArchivedWindowHeader: View {
    let group: ArchivedWindowGroup
    let selectWindow: () -> Void
    let openAndRemoveWindow: () -> Void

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
        }
        .textCase(nil)
    }
}
