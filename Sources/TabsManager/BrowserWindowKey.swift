import TabsManagerCore

struct BrowserWindowKey: Identifiable, Hashable {
    let browser: BrowserID
    let windowIndex: Int

    var id: String { "\(browser.rawValue)-\(windowIndex)" }
}
