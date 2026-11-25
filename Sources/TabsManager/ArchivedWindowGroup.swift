import Foundation
import TabsManagerCore

struct ArchivedWindowGroup: Identifiable, Equatable {
    let snapshotID: UUID?
    let browser: BrowserID
    let windowIndex: Int
    let tabs: [ArchivedTab]

    var id: String {
        "\(snapshotID?.uuidString ?? "legacy")-\(browser.rawValue)-\(windowIndex)"
    }

    var title: String {
        "\(browser.displayName) · Window \(windowIndex)"
    }
}
