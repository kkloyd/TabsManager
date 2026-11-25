import SwiftUI

struct OpenWindowHeader: View {
    let group: OpenWindowGroup
    let selectWindow: () -> Void
    let saveWindow: () -> Void
    let hibernateWindow: () -> Void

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
            Button(role: .destructive, action: hibernateWindow) {
                Label("Hibernate Window", systemImage: "moon.zzz.fill")
                    .foregroundStyle(.white)
                    .padding(.horizontal, Design.standardSpacing)
                    .padding(.vertical, Design.compactSpacing / 2)
                    .background(.red, in: .rect(cornerRadius: Design.compactSpacing))
            }
            .buttonStyle(.plain)
            .help("Hibernate Window")
        }
        .textCase(nil)
    }
}
