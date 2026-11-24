import SwiftUI

struct OpenWindowHeader: View {
    let group: OpenWindowGroup
    let selectWindow: () -> Void
    let saveWindow: () -> Void
    let hibernateWindow: () -> Void
    let totalTabCount: Int
    @State private var isConfirmingHibernate = false

    var body: some View {
        HStack(spacing: Design.standardSpacing) {
            Label(
                "\(group.key.browser.displayName) · Window \(group.key.windowIndex)",
                systemImage: "macwindow"
            )
            .bold()

            Text("^[\(group.tabs.count) tab](inflect: true)")
                .foregroundStyle(.secondary)

            Spacer()

            Button("Select Window", action: selectWindow)
                .help("Select Window")
            Button("Save Window", systemImage: "archivebox", action: saveWindow)
                .help("Save Window")
            Button(role: .destructive) {
                isConfirmingHibernate = true
            } label: {
                Label("Hibernate Window", systemImage: "moon.zzz.fill")
                    .foregroundStyle(.white)
                    .padding(.horizontal, Design.standardSpacing)
                    .padding(.vertical, Design.compactSpacing / 2)
                    .background(.red, in: .rect(cornerRadius: Design.compactSpacing))
            }
            .buttonStyle(.plain)
            .help("Hibernate Window")
            .confirmationDialog(
                "Hibernate this window?",
                isPresented: $isConfirmingHibernate,
                titleVisibility: .visible
            ) {
                Button(
                    "Save and Close Window (\(totalTabCount) Tabs)",
                    action: hibernateWindow
                )
            } message: {
                Text("TabShelf saves all \(totalTabCount) tabs in this browser window, including tabs hidden by search, then closes the window.")
            }
        }
        .textCase(nil)
    }
}
