import SwiftUI

struct OpenSiteHeader: View {
    let group: OpenSiteGroup
    let selectSite: () -> Void

    var body: some View {
        HStack(spacing: Design.standardSpacing) {
            Label(group.host, systemImage: "globe")
                .bold()

            Text("^[\(group.tabs.count) tab](inflect: true)")
                .foregroundStyle(.secondary)

            Spacer()

            Button("Select Site", action: selectSite)
                .help("Select all tabs on this website")
        }
        .textCase(nil)
    }
}
