import SwiftUI

struct OpenSelectedWithVeljaButton: View {
    let isEnabled: Bool
    let request: () -> Void

    var body: some View {
        Button("Open with Velja", systemImage: "globe", action: request)
            .disabled(!isEnabled)
            .help("Open with Velja (⇧⌘O)")
    }
}
