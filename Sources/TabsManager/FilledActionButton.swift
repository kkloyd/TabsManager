import SwiftUI

/// A colored header button for destructive window actions.
struct FilledActionButton: View {
    let title: String
    let systemImage: String
    let color: Color
    let action: () -> Void

    var body: some View {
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
