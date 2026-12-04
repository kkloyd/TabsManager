import AppKit
import Foundation

public enum ExtensionBridgeError: LocalizedError, Sendable {
    case notConnected(BrowserID)
    /// The browser was launched, but its extension never connected.
    case notInstalled(BrowserID)
    case failed(BrowserID, String)
    case timedOut(BrowserID)
    case disconnected(BrowserID)
    case missingTabID(BrowserID)
    case server(String)

    public var errorDescription: String? {
        switch self {
        case .notConnected(let browser):
            "\(browser.displayName) is running, but the TabsManager extension is not connected. See Settings → Browser Extension."
        case .notInstalled(let browser):
            "The TabsManager extension did not connect in \(browser.displayName). Install it in Settings → Browser Extension."
        case let .failed(browser, message):
            "\(browser.displayName): \(message)"
        case .timedOut(let browser):
            "\(browser.displayName) did not answer. Check that the TabsManager extension is enabled."
        case .disconnected(let browser):
            "\(browser.displayName) disconnected before it answered."
        case .missingTabID(let browser):
            "This \(browser.displayName) tab has no ID. Refresh and try again."
        case .server(let message):
            "The browser extension bridge could not start: \(message)"
        }
    }
}

/// Talks to the TabsManager extension in every browser but Safari. Each running browser
/// starts the helper in the app bundle, which connects to this socket. The extension sends the whole tab list whenever it changes, so reading
/// tabs needs no round trip; commands (show, close, open) wait for the extension's reply.
public actor ExtensionBridge {
    public static let shared = ExtensionBridge()
    public static let hostName = "com.tabsmanager.bridge"
    /// The Firefox and Zen extension's ID (manifest.firefox.json).
    public static let geckoExtensionID = "bridge@tabsmanager.app"
    /// The Chromium extension's ID, fixed by the "key" in manifest.chromium.json.
    public static let chromiumExtensionID = "fadaekadhdnpeogiaaflecpdcckflben"
    /// The helper (Sources/TabsManagerBridge) connects to this path.
    public static var defaultSocketURL: URL {
        .applicationSupportDirectory.appending(path: "TabsManager/bridge.sock")
    }

    private struct Pending {
        let connectionID: Int
        let browser: BrowserID
        let continuation: CheckedContinuation<Incoming, Error>
    }

    private var server: BridgeServer?
    private var connections: [Int: BridgeConnection] = [:]
    private var browsers: [Int: BrowserID] = [:]
    private var snapshots: [Int: [OpenTab]] = [:]
    private var pending: [Int: Pending] = [:]
    private var nextRequestID = 1
    private var onChange: (@Sendable (BrowserID) -> Void)?
    private var logURL: URL?

    public init() {}

    /// Connections, disconnections and tab counts, for "why is Firefox not connected?".
    /// Started fresh on each launch; holds no URLs or titles.
    public static var defaultLogURL: URL {
        .applicationSupportDirectory.appending(path: "TabsManager/Logs/bridge.log")
    }

    /// `onChange` is called when a browser connects, disconnects or sends new tabs.
    public func start(
        socketURL: URL = ExtensionBridge.defaultSocketURL,
        logURL: URL? = ExtensionBridge.defaultLogURL,
        onChange: @escaping @Sendable (BrowserID) -> Void
    ) throws {
        guard server == nil else { return }
        if let logURL {
            try? FileManager.default.createDirectory(
                at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try? Data().write(to: logURL)
            self.logURL = logURL
        }
        let server = BridgeServer()
        try server.start(at: socketURL)
        log("Listening on \(socketURL.path(percentEncoded: false))")
        self.server = server
        self.onChange = onChange
        Task {
            for await event in server.events { self.handle(event) }
        }
    }

    public func connectedBrowsers() -> Set<BrowserID> {
        Set(browsers.values)
    }

    /// Waits until the browser's extension connects. False on timeout.
    public func waitForConnection(_ browser: BrowserID, timeout: Duration) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while connectionID(for: browser) == nil {
            guard ContinuousClock.now < deadline, !Task.isCancelled else { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return true
    }

    /// The browser's tabs, or nil when its extension is not connected.
    public func tabs(for browser: BrowserID) async -> [OpenTab]? {
        guard let id = connectionID(for: browser) else { return nil }
        if snapshots[id] == nil {
            send(Command(type: "snapshot"), to: id)
            for _ in 0..<20 where snapshots[id] == nil && connections[id] != nil {
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        return snapshots[id] ?? []
    }

    public func activate(_ tab: OpenTab) async throws {
        let tabID = try Self.numericID(tab)
        try await request(tab.browser, Command(type: "activate", tabId: tabID))
        // The extension focused the window; bring the browser itself to the front too.
        if let appURL = tab.browser.applicationURL {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            _ = try? await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
        }
    }

    public func close(_ tabs: [OpenTab]) async throws {
        guard let browser = tabs.first?.browser else { return }
        let ids = try tabs.map(Self.numericID)
        try await request(browser, Command(type: "close", tabIds: ids))
    }

    public func open(_ urls: [URL], in browser: BrowserID) async throws {
        guard !urls.isEmpty else { return }
        try await request(
            browser, Command(type: "open", urls: urls.map(\.absoluteString)),
            timeout: .seconds(5) + .milliseconds(300 * urls.count)
        )
    }

    // MARK: - Messages

    struct Command: Encodable {
        let type: String
        var id: Int?
        var tabId: Int?
        var tabIds: [Int]?
        var urls: [String]?
    }

    struct Incoming: Decodable, Sendable {
        let type: String
        let parent: String?
        let parentPID: Int32?
        let id: Int?
        let ok: Bool?
        let error: String?
        let windows: [WindowPayload]?
    }

    struct WindowPayload: Decodable, Sendable {
        let id: Int
        let tabs: [TabPayload]
    }

    struct TabPayload: Decodable, Sendable {
        let id: Int
        let index: Int
        let title: String
        let url: String
        let active: Bool
    }

    /// Windows are numbered in the browser's own order, which stays put when focus moves.
    static func openTabs(from windows: [WindowPayload], browser: BrowserID) -> [OpenTab] {
        windows.enumerated().flatMap { offset, window in
            window.tabs.compactMap { tab -> OpenTab? in
                guard let url = URL(string: tab.url) else { return nil }
                return OpenTab(
                    browser: browser, windowIndex: offset + 1, tabIndex: tab.index + 1,
                    title: tab.title.isEmpty ? tab.url : tab.title, url: url, isActive: tab.active,
                    browserWindowID: String(window.id), browserTabID: String(tab.id)
                )
            }
        }
    }

    /// Which browser started the helper, from its running process. This works when the
    /// browser runs from a temporary copy, as Chrome does while an update waits to install.
    static func browser(forProcess pid: Int32) -> BrowserID? {
        guard let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
              let browser = BrowserID.matching(bundleIdentifier: id), browser.usesExtensionBridge else {
            return nil
        }
        return browser
    }

    /// Which browser started the helper, from the path of its executable. The process may
    /// sit in a helper app inside the browser's bundle, so every enclosing bundle is checked
    /// (Chrome's temporary copy is named "Google Chrome.app.bundle", not ".app").
    static func browser(forExecutable path: String) -> BrowserID? {
        var url = URL(filePath: path)
        while url.pathComponents.count > 1 {
            if ["app", "bundle"].contains(url.pathExtension), let id = Bundle(url: url)?.bundleIdentifier,
               let browser = BrowserID.matching(bundleIdentifier: id), browser.usesExtensionBridge {
                return browser
            }
            url.deleteLastPathComponent()
        }
        return nil
    }

    // MARK: - Internals

    private func handle(_ event: BridgeServer.Event) {
        switch event {
        case .opened(let connection):
            connections[connection.id] = connection
        case let .message(id, data):
            guard let message = try? JSONDecoder().decode(Incoming.self, from: data) else { return }
            receive(message, from: id)
        case .closed(let id):
            connections[id] = nil
            snapshots[id] = nil
            let browser = browsers.removeValue(forKey: id)
            log("Connection \(id) closed (\(browser?.displayName ?? "unknown browser"))")
            for (requestID, request) in pending where request.connectionID == id {
                pending[requestID] = nil
                request.continuation.resume(throwing: ExtensionBridgeError.disconnected(request.browser))
            }
            if let browser { onChange?(browser) }
        }
    }

    private func receive(_ message: Incoming, from id: Int) {
        switch message.type {
        case "host":
            guard let browser = message.parentPID.flatMap(Self.browser(forProcess:))
                    ?? message.parent.flatMap(Self.browser(forExecutable:)) else {
                log("Connection \(id) from an unknown browser: \(message.parent ?? "no path")")
                return
            }
            log("Connection \(id): \(browser.displayName) connected")
            browsers[id] = browser
            // The browser may have been running long before the app: ask for its tabs.
            send(Command(type: "snapshot"), to: id)
            onChange?(browser)
        case "tabs":
            guard let browser = browsers[id], let windows = message.windows else { return }
            let tabs = Self.openTabs(from: windows, browser: browser)
            if snapshots[id]?.count != tabs.count {
                log("Connection \(id): \(tabs.count) tabs in \(windows.count) windows")
            }
            snapshots[id] = tabs
            onChange?(browser)
        case "reply":
            guard let requestID = message.id, let request = pending.removeValue(forKey: requestID) else { return }
            request.continuation.resume(returning: message)
        default:
            break
        }
    }

    private func log(_ line: String) {
        guard let logURL, let handle = try? FileHandle(forWritingTo: logURL) else { return }
        defer { try? handle.close() }
        let stamp = Date.now.formatted(.iso8601)
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data("\(stamp) \(line)\n".utf8))
    }

    /// The newest connection wins when one browser has several (e.g. two profiles).
    private func connectionID(for browser: BrowserID) -> Int? {
        browsers.filter { $0.value == browser }.keys.max()
    }

    private func send(_ command: Command, to id: Int) {
        guard let connection = connections[id], let frame = try? BridgeFrame.encode(command) else { return }
        connection.send(frame)
    }

    private func request(_ browser: BrowserID, _ command: Command, timeout: Duration = .seconds(5)) async throws {
        guard let connectionID = connectionID(for: browser) else {
            throw ExtensionBridgeError.notConnected(browser)
        }
        let requestID = nextRequestID
        nextRequestID += 1
        var command = command
        command.id = requestID
        let reply = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Incoming, Error>) in
            pending[requestID] = Pending(connectionID: connectionID, browser: browser, continuation: continuation)
            send(command, to: connectionID)
            Task {
                try? await Task.sleep(for: timeout)
                self.expire(requestID)
            }
        }
        guard reply.ok == true else {
            throw ExtensionBridgeError.failed(browser, reply.error ?? "The extension reported an error.")
        }
    }

    private func expire(_ requestID: Int) {
        guard let request = pending.removeValue(forKey: requestID) else { return }
        request.continuation.resume(throwing: ExtensionBridgeError.timedOut(request.browser))
    }

    private static func numericID(_ tab: OpenTab) throws -> Int {
        guard let id = tab.browserTabID.flatMap(Int.init) else {
            throw ExtensionBridgeError.missingTabID(tab.browser)
        }
        return id
    }
}
