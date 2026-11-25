import Foundation

public actor ArchiveRepository {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? URL.applicationSupportDirectory
            .appending(path: "TabsManager", directoryHint: .isDirectory)
            .appending(path: "archive.json")

        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .millisecondsSince1970

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
    }

    public func load() throws -> [ArchivedTab] {
        guard FileManager.default.fileExists(
            atPath: fileURL.path(percentEncoded: false)
        ) else { return [] }
        let data = try Data(contentsOf: fileURL)
        return try decoder.decode(ArchiveDocument.self, from: data).tabs
    }

    public func save(_ tabs: [ArchivedTab]) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let document = ArchiveDocument(version: 1, tabs: tabs)
        let data = try encoder.encode(document)
        try data.write(to: fileURL, options: .atomic)
    }
}
