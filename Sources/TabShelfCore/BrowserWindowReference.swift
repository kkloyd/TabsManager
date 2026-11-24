public struct BrowserWindowReference: Hashable, Sendable {
    public let browser: BrowserID
    public let windowIndex: Int

    public init(browser: BrowserID, windowIndex: Int) {
        self.browser = browser
        self.windowIndex = windowIndex
    }
}
