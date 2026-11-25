import Darwin
import Foundation

enum ProcessRunner {
    /// Drain both pipes while the child runs. Polling also bounds cancellation and timeout latency.
    static func run(executableURL: URL, arguments: [String], timeout: TimeInterval = 30) -> ProcessResult {
        let process = Process()
        let output = Pipe()
        let errors = Pipe()
        defer {
            try? output.fileHandleForReading.close()
            try? output.fileHandleForWriting.close()
            try? errors.fileHandleForReading.close()
            try? errors.fileHandleForWriting.close()
        }
        process.executableURL = executableURL
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = errors

        do {
            try process.run()
        } catch {
            return ProcessResult(status: -1, output: "", error: error.localizedDescription)
        }
        // Only the child retains write ends; EOF is observable after it exits.
        try? output.fileHandleForWriting.close()
        try? errors.fileHandleForWriting.close()

        var descriptors = [
            pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0),
            pollfd(fd: errors.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
        ]
        var captured = [Data(), Data()]
        var buffer = [UInt8](repeating: 0, count: 65_536)
        let deadline = ContinuousClock.now.advanced(by: .seconds(timeout))
        var failure: String?

        while process.isRunning || descriptors.contains(where: { $0.fd >= 0 }) {
            if Task.isCancelled {
                failure = "Browser operation cancelled."
                break
            }
            if ContinuousClock.now >= deadline {
                failure = "Browser operation timed out."
                break
            }
            // EOF may arrive just before Foundation observes the child exit.
            // Avoid an extra 100 ms wait with no readable descriptors, while
            // preserving timeout/cancellation when a child closes pipes early.
            let pollTimeout: Int32 = descriptors.contains(where: { $0.fd >= 0 }) ? 100 : 10
            let ready = poll(&descriptors, nfds_t(descriptors.count), pollTimeout)
            if ready < 0 {
                if errno == EINTR { continue }
                failure = "Could not read browser process output."
                break
            }
            for index in descriptors.indices where descriptors[index].fd >= 0 {
                guard descriptors[index].revents != 0 else { continue }
                let count = read(descriptors[index].fd, &buffer, buffer.count)
                if count > 0 {
                    captured[index].append(contentsOf: buffer.prefix(count))
                } else if count == 0 {
                    descriptors[index].fd = -1
                } else if errno != EINTR && errno != EAGAIN {
                    failure = "Could not read browser process output."
                    break
                }
            }
            if failure != nil { break }
        }

        if failure != nil && process.isRunning {
            // Stop only our helper process, never the browser application.
            kill(process.processIdentifier, SIGKILL)
        }
        process.waitUntilExit()
        return ProcessResult(
            status: failure == nil ? process.terminationStatus : -1,
            output: String(decoding: captured[0], as: UTF8.self).trimmingCharacters(in: .newlines),
            error: failure ?? String(decoding: captured[1], as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}
