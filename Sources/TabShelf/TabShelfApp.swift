import SwiftUI

@main
struct TabShelfApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .frame(minWidth: 900, minHeight: 580)
        }
        .defaultSize(width: 1_080, height: 720)
        .commands {
            SidebarCommands()
            SearchCommands()
        }
    }
}
