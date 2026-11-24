import SwiftUI

struct ArchivedWindowHeader: View {
    let group: ArchivedWindowGroup
    let selectWindow: () -> Void
    let openAndRemoveWindow: () -> Void
    @State private var isConfirmingOpenAndRemove = false

    var body: some View {
        HStack(spacing: Design.standardSpacing) {
            Label(group.title, systemImage: "macwindow")
                .bold()

            Text("^[\(group.tabs.count) tab](inflect: true)")
                .foregroundStyle(.secondary)

            Spacer()

            Button("Select Window", action: selectWindow)
                .help("Select Window")
            Button("Open & Remove Window", systemImage: "arrow.up.forward.app.fill") {
                isConfirmingOpenAndRemove = true
            }
            .help("Open & Remove Window")
            .confirmationDialog(
                "Open and remove this window?",
                isPresented: $isConfirmingOpenAndRemove,
                titleVisibility: .visible
            ) {
                Button(
                    "Open & Remove \(group.tabs.count) Records",
                    action: openAndRemoveWindow
                )
            } message: {
                Text("The records are removed only after every tab opens successfully.")
            }
        }
        .textCase(nil)
    }
}
