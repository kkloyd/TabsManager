import SwiftUI

struct HibernateBanner: View {
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            Label {
                VStack(alignment: .leading, spacing: Design.compactSpacing / 2) {
                    Text("Snapshot before close")
                        .bold()
                    Text("Hibernate saves selected tabs locally before closing them. Use Save Snapshot to keep browser tabs open.")
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "moon.zzz.fill")
                    .foregroundStyle(.indigo)
                    .accessibilityHidden(true)
            }

            Spacer()

            Button("Dismiss", systemImage: "xmark", action: dismiss)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Dismiss")
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.indigo.opacity(0.08))
        .clipShape(.rect(cornerRadius: Design.cornerRadius))
    }
}
