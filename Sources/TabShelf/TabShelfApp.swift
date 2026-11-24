import SwiftUI

@main
struct TabShelfApp: App {
    private let model = AppServices.shared.model

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .frame(minWidth: 900, minHeight: 580)
        }
        .defaultSize(width: 1_080, height: 720)
        .commands {
            SidebarCommands()
            TabShelfCommands(model: model)
        }
    }
}
