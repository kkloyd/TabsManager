import SwiftUI

struct OpenSelectedWithVeljaButton: View {
    let urls: [URL]
    let isOpening: Bool
    let request: () -> Void

    var body: some View {
        Button("Open with Velja", systemImage: "globe", action: request)
            .disabled(urls.isEmpty || isOpening)
            .help("Open with Velja (⇧⌘O)")
    }
}
