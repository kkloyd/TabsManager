import SwiftUI

struct OpenWindowHeader: View {
    let group: OpenWindowGroup
    let selectWindow: () -> Void
    let saveWindow: () -> Void
    let hibernateWindow: () -> Void
    let closeWindow: () -> Void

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
            FilledActionButton(title: "Hibernate Window", systemImage: "moon.zzz.fill", color: .red, action: hibernateWindow)
            FilledActionButton(title: "Close Window", systemImage: "xmark.circle.fill", color: .orange, action: closeWindow)
        }
        .textCase(nil)
    }
}
