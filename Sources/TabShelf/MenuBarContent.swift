import SwiftUI

struct MenuBarContent: View {
    private let services = AppServices.shared

    var body: some View {
        Button(
            services.hotKey.preset == .off
                ? "Quick Switcher" : "Quick Switcher (\(services.hotKey.preset.title))"
        ) {
            // After the menu has closed, or the panel would lose focus right away.
            Task { services.quickSwitcher.show() }
        }
        Button("Open TabShelf Window") { services.showMainWindow() }
        Button("Refresh Tabs") { Task { await services.model.refreshTabs() } }
        Divider()
        SettingsLink { Text("Settings…") }
        Button("Quit TabShelf") { NSApp.terminate(nil) }
    }
}
