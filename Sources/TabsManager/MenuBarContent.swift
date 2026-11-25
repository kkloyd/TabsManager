import SwiftUI

struct MenuBarContent: View {
    private let services = AppServices.shared

    var body: some View {
        Button(
            services.hotKey.combo.map { "Quick Switcher (\($0.title))" } ?? "Quick Switcher"
        ) {
            // After the menu has closed, or the panel would lose focus right away.
            Task { services.quickSwitcher.show() }
        }
        Button("Open TabsManager Window") { services.showMainWindow() }
        Button("Refresh Tabs") { Task { await services.model.refreshTabs() } }
        Divider()
        SettingsLink { Text("Settings…") }
        Button("Quit TabsManager") { NSApp.terminate(nil) }
    }
}
