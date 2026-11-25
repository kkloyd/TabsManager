import SwiftUI
import TabsManagerCore

struct ArchivedTabRow: View, Equatable {
    let tab: ArchivedTab
    let isSelected: Bool
    let toggleSelection: () -> Void
    let copyURL: () -> Void
    let openWithVelja: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.tab == rhs.tab && lhs.isSelected == rhs.isSelected
    }

    var body: some View {
        HStack(spacing: Design.standardSpacing) {
            Button(
                isSelected ? "Deselect archived tab" : "Select archived tab",
                systemImage: isSelected ? "checkmark.circle.fill" : "circle",
                action: toggleSelection
            )
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            .help(isSelected ? "Deselect Tab" : "Select Tab")

            Image(systemName: tab.youtubeState == nil ? "globe" : "play.rectangle.fill")
                .foregroundStyle(tab.youtubeState == nil ? Color.secondary : Color.red)
                .accessibilityLabel(tab.youtubeState == nil ? "Web page" : "YouTube page")

            VStack(alignment: .leading, spacing: Design.compactSpacing / 2) {
                Text(tab.title.isEmpty ? tab.url.absoluteString : tab.title)
                    .lineLimit(1)
                Text(tab.url.absoluteString)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: Design.compactSpacing / 2) {
                Text(tab.browser.displayName)
                Text(tab.archivedAt, format: .relative(presentation: .named))
                    .foregroundStyle(.secondary)
            }
            .font(.callout)

            HStack(spacing: Design.standardSpacing) {
                TabURLActions(copyURL: copyURL, openWithVelja: openWithVelja)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
        .padding(.vertical, Design.compactSpacing / 2)
    }
}
