import SwiftUI

/// Shared by the visible row buttons and the right-click menu.
struct TabURLActions: View {
    let copyURL: () -> Void
    let openWithVelja: () -> Void

    var body: some View {
        Group {
            Button("Copy URL", systemImage: "doc.on.doc", action: copyURL)
                .help("Copy URL")
            Button("Open with Velja", systemImage: "globe", action: openWithVelja)
                .help("Open with Velja")
        }
    }
}
