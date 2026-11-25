import SwiftUI
import TabsManagerCore

struct ActiveTabRow: View, Equatable {
    let tab: OpenTab
    let isSelected: Bool
    var showWindow = false
    let toggleSelection: () -> Void
    let showTab: () -> Void
    let copyURL: () -> Void
    let openWithVelja: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.tab == rhs.tab && lhs.isSelected == rhs.isSelected && lhs.showWindow == rhs.showWindow
    }

    var body: some View {
        HStack(spacing: Design.standardSpacing) {
            Button(
                isSelected ? "Deselect tab" : "Select tab",
                systemImage: isSelected ? "checkmark.circle.fill" : "circle",
                action: toggleSelection
            )
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            .help(isSelected ? "Deselect Tab" : "Select Tab")

            Image(systemName: "circle.fill")
                .foregroundStyle(tab.isActive ? Color.green : Color.clear)
                .accessibilityLabel("Active Tab")
                .accessibilityHidden(!tab.isActive)
                .help("Active Tab")

            VStack(alignment: .leading, spacing: Design.compactSpacing / 2) {
                Text(tab.title.isEmpty ? tab.url.absoluteString : tab.title)
                    .lineLimit(1)
                Text(tab.url.absoluteString)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Text(showWindow ? "\(tab.browser.displayName) · Window \(tab.windowIndex)" : tab.browser.displayName)
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack(spacing: Design.standardSpacing) {
                Button("Show Tab", systemImage: "arrow.up.forward.app", action: showTab)
                    .help("Show Tab")

                TabURLActions(copyURL: copyURL, openWithVelja: openWithVelja)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
        .padding(.vertical, Design.compactSpacing / 2)
    }
}
