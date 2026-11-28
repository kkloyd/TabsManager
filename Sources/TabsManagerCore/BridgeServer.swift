import Darwin
import Foundation

/// Messages on the bridge socket: a 4-byte little-endian length, then that many bytes of
/// UTF-8 JSON. Firefox's native messaging uses the same framing, so the helper relays
/// messages without decoding them.
enum BridgeFrame {
    /// Far above any real tab list; a larger length means the stream is corrupt.
    static let maxLength = 64 << 20

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let json = try JSONEncoder().encode(value)
        var length = UInt32(json.count).littleEndian
        return Data(bytes: &length, count: 4) + json
    }

    enum Next: Equatable {
        case frame(Data)
        case incomplete
        case corrupt
    }

    /// Removes and returns the first whole message in `buffer`.
    static func next(from buffer: inout [UInt8]) -> Next {
        guard buffer.count >= 4 else { return .incomplete }
        let length = Int(buffer[0]) | Int(buffer[1]) << 8 | Int(buffer[2]) << 16 | Int(buffer[3]) << 24
        guard length <= maxLength else { return .corrupt }
        guard buffer.count >= 4 + length else { return .incomplete }
        let frame = Data(buffer[4..<(4 + length)])
        buffer.removeFirst(4 + length)
        return .frame(frame)
    }
}

/// Listens on a Unix socket for the extension helpers (one per running browser with the extension)
/// and turns each byte stream into whole messages. Events arrive in order in `events`.
final class BridgeServer: @unchecked Sendable {
    enum Event: Sendable {
        case opened(BridgeConnection)
        case message(connectionID: Int, Data)
        case closed(connectionID: Int)
    }

    let events: AsyncStream<Event>
    private let continuation: AsyncStream<Event>.Continuation
    private let queue = DispatchQueue(label: "TabsManager.BridgeServer")
    private var listener: Int32 = -1
    private var acceptSource: DispatchSourceRead?
    private var nextID = 1

    init() {
        (events, continuation) = AsyncStream.makeStream()
    }

    func start(at url: URL) throws {
        let path = url.path(percentEncoded: false)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        var address = sockaddr_un()
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else {
            throw ExtensionBridgeError.server("The socket path is too long: \(path)")
        }
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(path.utf8)) }

        // A socket file left by a previous run (or crash) would make bind fail.
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ExtensionBridgeError.server(String(cString: strerror(errno))) }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 8) == 0 else {
            let message = String(cString: strerror(errno))
            close(fd)
            throw ExtensionBridgeError.server(message)
        }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        listener = fd

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.acceptConnections() }
        acceptSource = source
        source.resume()
    }

    private func acceptConnections() {
        while true {
            let client = accept(listener, nil, nil)
            guard client >= 0 else { return }
            var on: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            let connection = BridgeConnection(id: nextID, fd: client, queue: queue, events: continuation)
            nextID += 1
            continuation.yield(.opened(connection))
            connection.start()
        }
    }
}

/// One helper, that is one running browser.
final class BridgeConnection: @unchecked Sendable {
    let id: Int
    private let fd: Int32
    private let queue: DispatchQueue
    /// Writes and the final close share one queue, so nothing writes to a closed descriptor.
    private let writeQueue = DispatchQueue(label: "TabsManager.BridgeConnection.write")
    private let events: AsyncStream<BridgeServer.Event>.Continuation
    private var buffer: [UInt8] = []
    private var source: DispatchSourceRead?
    private var isClosed = false

    init(id: Int, fd: Int32, queue: DispatchQueue, events: AsyncStream<BridgeServer.Event>.Continuation) {
        self.id = id
        self.fd = fd
        self.queue = queue
        self.events = events
    }

    func start() {
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.readAvailable() }
        // Strong on purpose: the descriptor must be closed even after the bridge lets go.
        source.setCancelHandler { [self] in closeDescriptor() }
        self.source = source
        source.resume()
    }

    func send(_ frame: Data) {
        writeQueue.async { [self] in
            guard !isClosed else { return }
            frame.withUnsafeBytes { raw in
                var offset = 0
                while offset < raw.count {
                    let written = write(fd, raw.baseAddress! + offset, raw.count - offset)
                    if written <= 0 { return }
                    offset += written
                }
            }
        }
    }

    private func readAvailable() {
        var chunk = [UInt8](repeating: 0, count: 64 * 1024)
        let count = read(fd, &chunk, chunk.count)
        guard count > 0 else { return finish() }
        buffer.append(contentsOf: chunk[0..<count])
        while true {
            switch BridgeFrame.next(from: &buffer) {
            case .frame(let frame): events.yield(.message(connectionID: id, frame))
            case .incomplete: return
            case .corrupt: return finish()
            }
        }
    }

    private func finish() {
        guard let source else { return }
        self.source = nil
        source.cancel()
        events.yield(.closed(connectionID: id))
    }

    private func closeDescriptor() {
        writeQueue.async { [self] in
            isClosed = true
            close(fd)
        }
    }
}
