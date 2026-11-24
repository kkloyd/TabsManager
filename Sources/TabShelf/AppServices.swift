import Foundation

/// Owns the single shared model so windows, menu commands and (later) the quick switcher agree.
@MainActor
final class AppServices {
    static let shared = AppServices()
    let model = AppModel()
    private init() {}
}
