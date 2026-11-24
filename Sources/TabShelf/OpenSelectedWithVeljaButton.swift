import SwiftUI

struct OpenSelectedWithVeljaButton: View {
    let urls: [URL]
    let isOpening: Bool
    let openURLs: ([URL]) -> Void
    @State private var pendingURLs: [URL] = []
    @State private var isConfirming = false

    var body: some View {
        Button("Open with Velja", systemImage: "globe", action: prepareConfirmation)
            .disabled(urls.isEmpty || isOpening)
            .help("Open with Velja")
            .confirmationDialog(
                "Open selected tabs with Velja?",
                isPresented: $isConfirming,
                titleVisibility: .visible
            ) {
                Button("Open \(pendingURLs.count) Tabs", action: confirmOpen)
                    .disabled(isOpening)
                Button("Cancel", role: .cancel, action: cancelOpen)
            } message: {
                Text("Choose a browser in Velja for these \(pendingURLs.count) links. Original tabs stay open and saved records stay on the shelf.")
            }
    }

    private func prepareConfirmation() {
        // Keep the confirmed batch stable even if a browser scan updates the selection.
        pendingURLs = urls
        isConfirming = true
    }

    private func confirmOpen() {
        let confirmedURLs = pendingURLs
        pendingURLs = []
        openURLs(confirmedURLs)
    }

    private func cancelOpen() {
        pendingURLs = []
    }
}
