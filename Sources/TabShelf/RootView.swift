import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow

    var body: some View {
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
        .onAppear {
            model.undoManager = undoManager
            AppServices.shared.openMainWindow = { openWindow(id: AppServices.mainWindowID) }
        }
        .onChange(of: undoManager) { model.undoManager = undoManager }
        .confirmationDialog(
            model.pendingConfirmation?.title ?? "",
            isPresented: Binding(
                get: { model.pendingConfirmation != nil },
                set: { if !$0 { model.pendingConfirmation = nil } }
            ),
            titleVisibility: .visible,
            presenting: model.pendingConfirmation
        ) { confirmation in
            Button(confirmation.confirmLabel) {
                Task { await model.confirm(confirmation) }
            }
        } message: { confirmation in
            Text(confirmation.message)
        }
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
