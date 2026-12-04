// The native messaging host for the TabsManager extension (every browser but Safari).
//
// The browser starts this program and talks to it over stdin/stdout. Each message is a
// 4-byte little-endian length followed by that many bytes of UTF-8 JSON. The app listens
// on a Unix socket with the same framing, so whole messages are passed through unchanged
// in both directions. While the app is not running, messages from the browser are dropped
// and the socket is retried every second; the app asks for a fresh tab list on connect.
//
// The socket path must match ExtensionBridge.defaultSocketURL in TabsManagerCore.
import Darwin
import Foundation

let socketPath = URL.applicationSupportDirectory
    .appending(path: "TabsManager/bridge.sock").path(percentEncoded: false)

final class Relay: @unchecked Sendable {
    private let lock = NSLock()
    private var appSocket: Int32 = -1

    func run() -> Never {
        signal(SIGPIPE, SIG_IGN)
        Thread.detachNewThread { self.relayBrowserToApp() }
        while true {
            let socket = connectToApp()
            lock.withLock { appSocket = socket }
            _ = sendToApp(helloFrame())
            relayAppToBrowser(socket)
            lock.withLock { appSocket = -1 }
            close(socket)
        }
    }

    /// Reads whole messages from the browser. The browser closing stdin ends the helper.
    private func relayBrowserToApp() {
        while true {
            guard let header = readExactly(STDIN_FILENO, count: 4) else { exit(0) }
            let length = header.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) }
            guard let body = readExactly(STDIN_FILENO, count: Int(length)) else { exit(0) }
            _ = sendToApp(header + body)
        }
    }

    /// The app only ever writes whole messages, so its stream can be copied as is.
    private func relayAppToBrowser(_ socket: Int32) {
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let count = read(socket, &buffer, buffer.count)
            guard count > 0 else { return }
            guard writeAll(STDOUT_FILENO, Data(buffer[0..<count])) else { exit(0) }
        }
    }

    private func sendToApp(_ data: Data) -> Bool {
        lock.withLock {
            guard appSocket >= 0 else { return false }
            return writeAll(appSocket, data)
        }
    }

    /// Tells the app which browser this is: the process that started us, by ID and path.
    private func helloFrame() -> Data {
        let parentID = getppid()
        var path = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(parentID, &path, UInt32(path.count))
        let parent = length > 0 ? String(decoding: path.prefix(Int(length)), as: UTF8.self) : ""
        let hello: [String: Any] = ["type": "host", "parent": parent, "parentPID": Int(parentID)]
        let json = (try? JSONSerialization.data(withJSONObject: hello)) ?? Data()
        var size = UInt32(json.count).littleEndian
        return Data(bytes: &size, count: 4) + json
    }

    private func connectToApp() -> Int32 {
        while true {
            let socket = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
            if socket >= 0 {
                var address = sockaddr_un()
                address.sun_family = sa_family_t(AF_UNIX)
                withUnsafeMutableBytes(of: &address.sun_path) { raw in
                    let bytes = Array(socketPath.utf8.prefix(raw.count - 1))
                    raw.copyBytes(from: bytes)
                }
                let result = withUnsafePointer(to: &address) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        connect(socket, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                    }
                }
                if result == 0 { return socket }
                close(socket)
            }
            sleep(1)
        }
    }
}

func readExactly(_ fd: Int32, count: Int) -> Data? {
    var data = Data(count: count)
    var offset = 0
    while offset < count {
        let read = data.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress! + offset, count - offset) }
        if read <= 0 { return nil }
        offset += read
    }
    return data
}

func writeAll(_ fd: Int32, _ data: Data) -> Bool {
    data.withUnsafeBytes { raw in
        var offset = 0
        while offset < raw.count {
            let written = write(fd, raw.baseAddress! + offset, raw.count - offset)
            if written <= 0 { return false }
            offset += written
        }
        return true
    }
}

Relay().run()
