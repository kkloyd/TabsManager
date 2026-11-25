import SwiftUI

@main
struct TabShelfApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(SettingsKey.showMenuBarIcon) private var showMenuBarIcon = true
    private let services = AppServices.shared

    var body: some Scene {
        // A single window: opening it again brings the existing one forward.
        Window("TabShelf", id: AppServices.mainWindowID) {
            RootView(model: services.model)
                .frame(minWidth: 900, minHeight: 580)
        }
        .defaultSize(width: 1_080, height: 720)
        .defaultLaunchBehavior(.presented)
        .commands {
            SidebarCommands()
            TabShelfCommands(model: services.model)
        }

        Settings {
            SettingsView(hotKey: services.hotKey)
        }

        MenuBarExtra("TabShelf", systemImage: "rectangle.stack", isInserted: $showMenuBarIcon) {
            MenuBarContent()
        }
    }
}
