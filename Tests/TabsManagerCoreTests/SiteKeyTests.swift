import Foundation
import Testing
@testable import TabsManagerCore

struct SiteKeyTests {
    @Test
    func stripsWwwAndLowercases() {
        #expect(SiteKey.host(for: URL(string: "https://WWW.GitHub.com/a")!) == "github.com")
        #expect(SiteKey.host(for: URL(string: "http://docs.example.com:8080/x")!) == "docs.example.com")
    }

    @Test
    func nonWebURLsGoToOther() {
        #expect(SiteKey.host(for: URL(string: "chrome://newtab")!) == "Other")
        #expect(SiteKey.host(for: URL(string: "file:///tmp/a.html")!) == "Other")
        #expect(SiteKey.host(for: URL(string: "about:blank")!) == "Other")
    }
}
