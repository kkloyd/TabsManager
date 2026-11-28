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
            filledButton("Hibernate Window", systemImage: "moon.zzz.fill", color: .red, action: hibernateWindow)
            filledButton("Close Window", systemImage: "xmark.circle.fill", color: .orange, action: closeWindow)
        }
        .textCase(nil)
    }

    private func filledButton(
        _ title: String, systemImage: String, color: Color, action: @escaping () -> Void
    ) -> some View {
        Button(role: .destructive, action: action) {
            Label(title, systemImage: systemImage)
                .foregroundStyle(.white)
                .padding(.horizontal, Design.standardSpacing)
                .padding(.vertical, Design.compactSpacing / 2)
                .background(color, in: .rect(cornerRadius: Design.compactSpacing))
        }
        .buttonStyle(.plain)
        .help(title)
    }
}
