import AppKit

/// Owns the objects that outlive any one window: the shared model, the global hotkey
/// and the quick switcher.
@MainActor
final class AppServices {
    /// Migrates TabShelf's data first: the model and hotkey read it as they are created.
    static let shared: AppServices = {
        LegacyMigration.run()
        return AppServices()
    }()
    static let mainWindowID = "main"

    let model = AppModel()
    let hotKey = GlobalHotKey()
    private(set) lazy var quickSwitcher = QuickSwitcherController(
        model: model,
        showMainWindow: { [weak self] in self?.showMainWindow() }
    )
    /// Supplied by the main window; stays usable after that window is closed.
    var openMainWindow: (() -> Void)?

    private init() {}

    func start() {
        hotKey.start { [weak self] in self?.quickSwitcher.toggle() }
    }

    func showMainWindow() {
        openMainWindow?()
        NSApp.activate()
        NSApp.windows
            .first { $0.identifier?.rawValue.hasPrefix(Self.mainWindowID) == true }?
            .orderFrontRegardless()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppServices.shared.start()
    }

    /// The hotkey and menu bar item keep working with no window open.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
