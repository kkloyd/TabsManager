import Foundation
import Testing
@testable import TabsManagerCore

struct YouTubeStateTests {
    @Test
    func parsesWatchURL() throws {
        let url = try #require(URL(string: "https://www.youtube.com/watch?v=video123&list=playlist456&t=1h2m3s"))
        let state = try #require(YouTubeState(url: url))

        #expect(state.videoID == "video123")
        #expect(state.playlistID == "playlist456")
        #expect(state.positionSeconds == 3_723)
    }

    @Test
    func parsesShortURL() throws {
        let url = try #require(URL(string: "https://youtu.be/video123?t=90"))
        let state = try #require(YouTubeState(url: url))

        #expect(state.videoID == "video123")
        #expect(state.positionSeconds == 90)
    }

    @Test
    func ignoresOtherHosts() throws {
        let url = try #require(URL(string: "https://example.com/watch?v=video123"))
        #expect(YouTubeState(url: url) == nil)
    }
}
