import Foundation

public struct YouTubeState: Hashable, Codable, Sendable {
    public let videoID: String?
    public let playlistID: String?
    public let positionSeconds: Int?

    public init?(url: URL) {
        guard let host = url.host()?.lowercased(),
              host == "youtube.com" || host.hasSuffix(".youtube.com") || host == "youtu.be" else {
            return nil
        }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let query = components?.queryItems ?? []

        if host == "youtu.be" {
            videoID = url.pathComponents.dropFirst().first
        } else {
            videoID = query.first(where: { $0.name == "v" })?.value
        }

        playlistID = query.first(where: { $0.name == "list" })?.value

        let rawPosition = query.first(where: { $0.name == "t" || $0.name == "start" })?.value
        positionSeconds = Self.parsePosition(rawPosition)
    }

    private static func parsePosition(_ value: String?) -> Int? {
        guard let value, !value.isEmpty else { return nil }
        if let seconds = Int(value) { return seconds }

        let pattern = /(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?/
        guard let match = value.wholeMatch(of: pattern) else { return nil }

        let hours = Int(match.1 ?? "0") ?? 0
        let minutes = Int(match.2 ?? "0") ?? 0
        let seconds = Int(match.3 ?? "0") ?? 0
        let total = hours * 3_600 + minutes * 60 + seconds
        return total > 0 ? total : nil
    }
}
