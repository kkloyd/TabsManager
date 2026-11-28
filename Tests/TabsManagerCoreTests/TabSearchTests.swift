import Foundation
import Testing
@testable import TabsManagerCore

struct TabSearchTests {
    private func tab(
        _ title: String, _ url: String, browser: BrowserID = .chrome,
        window: Int = 1, position: Int = 1, active: Bool = false
    ) -> OpenTab {
        OpenTab(
            browser: browser, windowIndex: window, tabIndex: position,
            title: title, url: URL(string: url)!, isActive: active
        )
    }

    private func matches(_ raw: String, _ tab: OpenTab, duplicates: Set<String> = []) -> Bool {
        TabSearch.matches(
            TabSearch.entry(for: tab), tab: tab,
            query: TabSearchQuery(raw), duplicateURLs: duplicates
        )
    }

    private let pulls = "https://github.com/acme/app/pulls"

    @Test
    func pipeSeparatesAlternatives() {
        let claude = tab("Claude Code tips", "https://youtube.com/watch?v=aaa")
        let agent = tab("Codex agent", "https://youtube.com/watch?v=bbb")
        let codexOnly = tab("Codex news", "https://youtube.com/watch?v=ccc")
        let firefox = tab("Claude", "https://claude.ai", browser: .firefox)
        let query = "claude | codex agent"
        #expect(matches(query, claude))
        #expect(matches(query, agent))
        #expect(!matches(query, codexOnly))
        #expect(matches("b:firefox claude | nothing", firefox))
        #expect(!matches("b:firefox claude | codex", claude))
        #expect(!matches("claude | codex -tips", claude))
        #expect(matches("\"a | b\" | claude", claude))
        #expect(!matches("\"a | b\"", claude))
        #expect(matches("| claude |", claude))
        #expect(TabSearchQuery("| claude |").includeGroups == [["claude"]])
    }

    @Test
    func allWordsMustMatchInAnyOrderAcrossFields() {
        let t = tab("Pull requests · acme/app", pulls)
        #expect(matches("github pull", t))
        #expect(matches("pull github", t))
        #expect(!matches("github foo", t))
        #expect(matches("", t))
    }

    @Test
    func quotedPhraseIsOneWord() {
        let t = tab("Pull requests", pulls)
        #expect(matches("\"pull requests\"", t))
        #expect(!matches("\"requests pull\"", t))
    }

    @Test
    func leadingDashExcludes() {
        let t = tab("Pull requests", pulls)
        #expect(!matches("pull -github", t))
        #expect(matches("pull -youtube", t))
        #expect(matches("\"-pull\"", tab("-pull notes", "https://example.com")))
    }

    @Test
    func browserFilterMatchesByPrefix() {
        let chrome = tab("A", "https://a.com", browser: .chrome)
        let chromium = tab("A", "https://a.com", browser: .chromium)
        let safari = tab("A", "https://a.com", browser: .safari)
        #expect(matches("b:chr", chrome))
        #expect(matches("b:chr", chromium))
        #expect(!matches("b:chr", safari))
        #expect(matches("browser:safari", safari))
        #expect(matches("b:google", chrome))
    }

    @Test
    func siteWindowAndStateFilters() {
        let t = tab("Video", "https://www.youtube.com/watch?v=1", window: 2, active: true)
        #expect(matches("d:youtube", t))
        #expect(!matches("d:github", t))
        #expect(matches("w:2", t))
        #expect(!matches("w:1", t))
        #expect(matches("w:1 w:2", t))
        #expect(matches("is:active", t))
        #expect(!matches("is:active", tab("x", "https://a.com")))
        #expect(matches("is:yt", t))
        #expect(!matches("is:yt", tab("x", "https://a.com")))
        #expect(matches("is:dup", t, duplicates: [t.url.absoluteString]))
        #expect(!matches("is:dup", t))
    }

    @Test
    func unknownKeyAndBadValuesAreTreatedAsText() {
        let t = tab("See https://example.com", "https://example.com/page")
        #expect(matches("https://example.com", t))
        #expect(!matches("w:abc", t))
        #expect(!matches("is:nope", t))
        #expect(matches("b:", t))
    }

    @Test
    func ignoresDiacriticsAndCase() {
        let t = tab("Café Spring", "https://example.com")
        #expect(matches("cafe", t))
        #expect(matches("SPRING", t))
    }

    @Test
    func wwwPrefixIsIgnoredForHostPrefixMatches() {
        let entry = TabSearch.entry(for: tab("x", "https://www.example.com/a"))
        #expect(entry.host == "example.com")
    }

    @Test
    func ranksTitlePrefixAboveUrlOnlyAndActiveBreaksTies() {
        let urlOnly = tab("Notes", "https://example.com/swift", position: 1)
        let titlePrefix = tab("Swift book", "https://example.com/a", position: 2)
        let wordStart = tab("The Swift book", "https://example.com/b", position: 3)
        let activeTie = tab("The Swift guide", "https://example.com/c", position: 4, active: true)

        let ranked = TabSearch.rank(
            [urlOnly, wordStart, titlePrefix, activeTie],
            entries: [:], query: TabSearchQuery("swift"), duplicateURLs: []
        )
        #expect(ranked.map(\.id) == [titlePrefix.id, activeTie.id, wordStart.id, urlOnly.id])
    }

    @Test
    func rankDropsNonMatches() {
        let a = tab("Alpha", "https://a.com")
        let b = tab("Beta", "https://b.com")
        let ranked = TabSearch.rank([a, b], entries: [:], query: TabSearchQuery("beta"), duplicateURLs: [])
        #expect(ranked.map(\.id) == [b.id])
    }

    @Test
    func archivedTabsAreSearchableToo() {
        let archived = ArchivedTab(openTab: tab("Café", "https://a.com", window: 3))
        #expect(
            TabSearch.matches(
                TabSearch.entry(for: archived), tab: archived,
                query: TabSearchQuery("cafe w:3"), duplicateURLs: []
            )
        )
    }
}
