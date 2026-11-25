import SwiftUI

struct ScanWarningsView: View {
    let warnings: [String]

    var body: some View {
        DisclosureGroup("Some browsers need attention") {
            VStack(alignment: .leading, spacing: Design.compactSpacing) {
                ForEach(warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, Design.compactSpacing)
        }
    }
}
