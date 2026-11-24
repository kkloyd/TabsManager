import Foundation

struct ArchiveDocument: Codable, Sendable {
    let version: Int
    let tabs: [ArchivedTab]
}
