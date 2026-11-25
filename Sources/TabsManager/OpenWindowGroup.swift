import TabsManagerCore

struct OpenWindowGroup: Identifiable, Equatable {
    let key: BrowserWindowKey
    let browserWindowID: String?
    let tabs: [OpenTab]
    let totalTabCount: Int

    var id: String {
        "\(key.browser.rawValue)-\(browserWindowID.map { "id-\($0)" } ?? "index-\(key.windowIndex)")"
    }
}
