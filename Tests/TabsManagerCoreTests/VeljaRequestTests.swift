import Foundation
import Testing
@testable import TabsManagerCore

struct VeljaRequestTests {
    @Test
    func singleLinkUsesBrowserPicker() throws {
        let url = try #require(URL(string: "https://example.com/read"))
        let request = try VeljaRequest.openURL(for: [url])
        let components = try #require(URLComponents(url: request, resolvingAgainstBaseURL: false))

        #expect(components.scheme == "velja")
        #expect(components.path == "open")
        #expect(components.queryItems == [
            URLQueryItem(name: "url", value: url.absoluteString),
            URLQueryItem(name: "prompt", value: nil)
        ])
    }

    @Test
    func preservesQueryFragmentUnicodeAndPlusSigns() throws {
        let url = try #require(URL(string: "https://example.com/тест?q=C++&list=PL123&index=2&t=74s&escaped=%26%23#chapter-2"))
        let request = try VeljaRequest.openURL(for: [url])
        let components = try #require(URLComponents(url: request, resolvingAgainstBaseURL: false))

        #expect(components.queryItems?.first?.value == url.absoluteString)
        #expect(components.fragment == nil)
        #expect(!request.absoluteString.contains("+"))
    }

    @Test
    func sourceQueryCannotOverrideVeljaParameters() throws {
        let url = try #require(URL(string: "https://example.com/?app=org.mozilla.firefox&prompt=false&url=https://other.example"))
        let request = try VeljaRequest.openURL(for: [url])
        let items = try #require(URLComponents(url: request, resolvingAgainstBaseURL: false)?.queryItems)

        #expect(items.count == 2)
        #expect(items[0].value == url.absoluteString)
        #expect(items[1] == URLQueryItem(name: "prompt", value: nil))
    }

    @Test
    func batchPreservesOrderAndDuplicatesInOneRequest() throws {
        let first = try #require(URL(string: "https://example.com/first"))
        let second = try #require(URL(string: "http://example.com/second"))
        let request = try VeljaRequest.openURL(for: [first, second, first])
        let items = try #require(URLComponents(url: request, resolvingAgainstBaseURL: false)?.queryItems)

        #expect(items.filter { $0.name == "url" }.compactMap(\.value) == [
            first.absoluteString, second.absoluteString, first.absoluteString
        ])
        #expect(items.count { $0.name == "prompt" } == 1)
    }

    @Test
    func supportsLargeSelections() throws {
        let urls = try (1...250).map { index in
            try #require(URL(string: "https://example.com/watch?v=\(index)&list=queue&t=12s"))
        }
        let request = try VeljaRequest.openURL(for: urls)
        let items = try #require(URLComponents(url: request, resolvingAgainstBaseURL: false)?.queryItems)

        #expect(items.filter { $0.name == "url" }.compactMap(\.value) == urls.map(\.absoluteString))
    }

    @Test
    func rejectsEmptySelection() {
        #expect(throws: VeljaRequestError.self) {
            try VeljaRequest.openURL(for: [])
        }
    }

    @Test(arguments: ["chrome://newtab", "about:blank", "file:///tmp/test.html", "javascript:alert(1)", "velja:open?url=x", "/relative/path", "https:/missing-host"])
    func rejectsUnsupportedLinksWithoutSendingPartialBatch(_ value: String) throws {
        let valid = try #require(URL(string: "https://example.com"))
        let unsupported = try #require(URL(string: value))

        #expect(throws: VeljaRequestError.self) {
            try VeljaRequest.openURL(for: [valid, unsupported])
        }
    }
}
