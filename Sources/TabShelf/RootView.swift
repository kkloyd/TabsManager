import SwiftUI

struct RootView: View {
    @State private var model = AppModel()

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            SidebarView(model: model)
        } detail: {
            Group {
                switch model.section {
                case .active:
                    ActiveTabsView(model: model)
                case .archived:
                    ArchivedTabsView(model: model)
                }
            }
            .navigationTitle(model.section.title)
        }
        .task(model.start)
        .alert(item: $model.alert) { alert in
            if let settingsURL = alert.settingsURL {
                Alert(
                    title: Text(alert.title), message: Text(alert.message),
                    primaryButton: .default(Text("Open Settings")) { NSWorkspace.shared.open(settingsURL) },
                    secondaryButton: alert.diagnosticURL.map { url in
                        .default(Text("Open Log")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    } ?? .cancel(Text("OK"))
                )
            } else if let url = alert.diagnosticURL {
                Alert(
                    title: Text(alert.title), message: Text(alert.message),
                    primaryButton: .default(Text("Open Log")) { NSWorkspace.shared.activateFileViewerSelecting([url]) },
                    secondaryButton: .cancel(Text("OK"))
                )
            } else {
                Alert(title: Text(alert.title), message: Text(alert.message), dismissButton: .default(Text("OK")))
            }
        }
    }
}
