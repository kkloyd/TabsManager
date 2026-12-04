import Darwin
import Foundation
import Testing
@testable import TabsManagerCore

/// Stands in for the helper: a blocking client on the bridge socket.
private final class FakeHelper {
    let fd: Int32
    private var buffer: [UInt8] = []

    init(path: String) throws {
        fd = socket(AF_UNIX, SOCK_STREAM, 0)
        var timeout = timeval(tv_sec: 3, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(path.utf8)) }
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        try #require(result == 0)
    }

    deinit { close(fd) }

    func send(_ object: [String: Any]) throws {
        let json = try JSONSerialization.data(withJSONObject: object)
        var length = UInt32(json.count).littleEndian
        let frame = Data(bytes: &length, count: 4) + json
        _ = frame.withUnsafeBytes { write(fd, $0.baseAddress!, $0.count) }
    }

    /// The next message; `skippingSnapshots` drops tab-list requests, which may come any time.
    func receive(skippingSnapshots: Bool = false) throws -> [String: Any] {
        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            if case .frame(let frame) = BridgeFrame.next(from: &buffer) {
                let message = try #require(try JSONSerialization.jsonObject(with: frame) as? [String: Any])
                if skippingSnapshots, message["type"] as? String == "snapshot" { continue }
                return message
            }
            let count = read(fd, &chunk, chunk.count)
            try #require(count > 0, "the bridge sent nothing")
            buffer += chunk[0..<count]
        }
    }
}

/// An app bundle with Firefox's bundle ID, so the bridge recognises the "browser".
private func fakeBrowserExecutable(in directory: URL, bundleID: String = "org.mozilla.firefox") throws -> String {
    try makeFakeApp(at: directory.appending(path: "Fake.app"), bundleID: bundleID)
}

private func makeFakeApp(at bundle: URL, bundleID: String) throws -> String {
    let app = bundle.appending(path: "Contents")
    try FileManager.default.createDirectory(at: app.appending(path: "MacOS"), withIntermediateDirectories: true)
    let plist: [String: Any] = ["CFBundleIdentifier": bundleID, "CFBundleExecutable": "fake"]
    try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        .write(to: app.appending(path: "Info.plist"))
    return app.appending(path: "MacOS/fake").path(percentEncoded: false)
}

struct ExtensionBridgeTests {
    @Test
    func framesAreSplitOnlyWhenComplete() throws {
        let frame = try BridgeFrame.encode(["type": "snapshot"])
        var buffer = Array(frame.prefix(6))
        #expect(BridgeFrame.next(from: &buffer) == .incomplete)
        buffer = Array(frame + frame)
        #expect(BridgeFrame.next(from: &buffer) == .frame(frame.dropFirst(4)))
        #expect(buffer.count == frame.count)
        var huge: [UInt8] = [0xFF, 0xFF, 0xFF, 0x7F]
        #expect(BridgeFrame.next(from: &huge) == .corrupt)
    }

    @Test
    func windowsBecomeOpenTabsWithStableIDs() {
        let windows = [
            ExtensionBridge.WindowPayload(id: 7, tabs: [
                .init(id: 10, index: 0, title: "", url: "https://a.example/", active: false),
                .init(id: 11, index: 1, title: "B", url: "https://b.example/", active: true),
            ]),
            ExtensionBridge.WindowPayload(id: 3, tabs: [
                .init(id: 12, index: 0, title: "C", url: "about:blank", active: true),
            ]),
        ]
        let tabs = ExtensionBridge.openTabs(from: windows, browser: .zen)
        #expect(tabs.map(\.windowIndex) == [1, 1, 2])
        #expect(tabs.map(\.tabIndex) == [1, 2, 1])
        #expect(tabs.map(\.browserTabID) == ["10", "11", "12"])
        #expect(tabs.first?.title == "https://a.example/")
        #expect(tabs.allSatisfy { $0.browser == .zen })
    }

    @Test
    func theHelperIsMatchedToItsBrowserByBundleID() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let firefox = try fakeBrowserExecutable(in: directory.appending(path: "f"))
        let chrome = try fakeBrowserExecutable(in: directory.appending(path: "c"), bundleID: "com.google.Chrome")
        let safari = try fakeBrowserExecutable(in: directory.appending(path: "s"), bundleID: "com.apple.Safari")
        #expect(ExtensionBridge.browser(forExecutable: firefox) == .firefox)
        #expect(ExtensionBridge.browser(forExecutable: chrome) == .chrome)
        #expect(ExtensionBridge.browser(forExecutable: safari) == nil)
        #expect(ExtensionBridge.browser(forExecutable: "/usr/bin/true") == nil)
    }

    @Test
    func aHelperAppInsideTheBrowserIsMatchedToTheBrowser() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let browser = directory.appending(path: "Helium.app")
        _ = try makeFakeApp(at: browser, bundleID: "net.imput.helium")
        let helper = try makeFakeApp(
            at: browser.appending(path: "Contents/Frameworks/Helium Helper.app"), bundleID: "net.imput.helium.helper"
        )
        #expect(ExtensionBridge.browser(forExecutable: helper) == .helium)
    }

    @Test
    func chromesTemporaryUpdateCopyIsRecognised() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let clone = try makeFakeApp(
            at: directory.appending(path: "code_sign_clone.X/Google Chrome.app.bundle"), bundleID: "com.google.Chrome"
        )
        #expect(ExtensionBridge.browser(forExecutable: clone) == .chrome)
        #expect(ExtensionBridge.browser(forProcess: getpid()) == nil)
    }

    @Test
    func tabsArriveAndCommandsWaitForTheReply() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = try fakeBrowserExecutable(in: directory)
        let socketURL = URL.temporaryDirectory.appending(path: "tm-\(UInt16.random(in: 0...UInt16.max)).sock")
        defer { unlink(socketURL.path(percentEncoded: false)) }

        let bridge = ExtensionBridge()
        try await bridge.start(socketURL: socketURL, logURL: nil) { _ in }
        let helper = try FakeHelper(path: socketURL.path(percentEncoded: false))
        try helper.send(["type": "host", "parent": executable])
        #expect(try helper.receive()["type"] as? String == "snapshot")
        #expect(await bridge.connectedBrowsers() == [.firefox])

        try helper.send(["type": "tabs", "windows": [
            ["id": 1, "focused": true, "tabs": [
                ["id": 41, "index": 0, "title": "One", "url": "https://one.example/", "active": true],
                ["id": 42, "index": 1, "title": "Two", "url": "https://two.example/", "active": false],
            ]],
        ]])
        var tabs: [OpenTab] = []
        for _ in 0..<100 where tabs.isEmpty {
            tabs = await bridge.tabs(for: .firefox) ?? []
            if tabs.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        }
        #expect(tabs.map(\.title) == ["One", "Two"])

        // Close waits for the extension's answer; an error answer becomes a thrown error.
        let closing = Task { try await bridge.close([tabs[1]]) }
        let close = try helper.receive(skippingSnapshots: true)
        #expect(close["type"] as? String == "close")
        #expect(close["tabIds"] as? [Int] == [42])
        try helper.send(["type": "reply", "id": close["id"] as Any, "ok": true])
        try await closing.value

        let opening = Task { try await bridge.open([URL(string: "https://three.example/")!], in: .firefox) }
        let open = try helper.receive(skippingSnapshots: true)
        #expect(open["urls"] as? [String] == ["https://three.example/"])
        try helper.send(["type": "reply", "id": open["id"] as Any, "ok": false, "error": "blocked"])
        await #expect(throws: ExtensionBridgeError.self) { try await opening.value }

        #expect(await bridge.tabs(for: .zen) == nil)
    }

    @Test
    func aDisconnectFailsTheWaitingCommand() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = try fakeBrowserExecutable(in: directory)
        let socketURL = URL.temporaryDirectory.appending(path: "tm-\(UInt16.random(in: 0...UInt16.max)).sock")
        defer { unlink(socketURL.path(percentEncoded: false)) }

        let bridge = ExtensionBridge()
        try await bridge.start(socketURL: socketURL, logURL: nil) { _ in }
        var helper: FakeHelper? = try FakeHelper(path: socketURL.path(percentEncoded: false))
        try helper?.send(["type": "host", "parent": executable])
        _ = try helper?.receive()

        let tab = OpenTab(browser: .firefox, windowIndex: 1, tabIndex: 1, title: "x",
                          url: URL(string: "https://x.example/")!, isActive: true,
                          browserWindowID: "1", browserTabID: "5")
        let closing = Task { try await bridge.close([tab]) }
        _ = try helper?.receive(skippingSnapshots: true)
        helper = nil // the browser quits

        await #expect(throws: ExtensionBridgeError.self) { try await closing.value }
        for _ in 0..<100 where await !bridge.connectedBrowsers().isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await bridge.connectedBrowsers().isEmpty)
    }
}
