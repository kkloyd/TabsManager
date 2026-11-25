import Foundation
import Testing
@testable import TabsManagerCore

struct ProcessRunnerTests {
    @Test(.timeLimit(.minutes(1)))
    func drainsLargeOutputFromBothPipes() async {
        let result = await Task.detached {
            ProcessRunner.run(
                executableURL: URL(filePath: "/bin/sh"),
                arguments: ["-c", "dd if=/dev/zero bs=65536 count=16 2>/dev/null; dd if=/dev/zero bs=65536 count=16 >&2 2>/dev/null"]
            )
        }.value
        #expect(result.status == 0)
        #expect(result.output.utf8.count == 1_048_576)
        #expect(result.error.utf8.count == 1_048_576)
    }

    @Test
    func preservesUnicodeAndFailureStatus() async {
        let result = await Task.detached {
            ProcessRunner.run(executableURL: URL(filePath: "/bin/sh"), arguments: [
                "-c", "printf 'Привет 🌎\\n'; printf 'failure\\n' >&2; exit 7"
            ])
        }.value
        #expect(result.status == 7)
        #expect(result.output == "Привет 🌎")
        #expect(result.error == "failure")
    }

    @Test(.timeLimit(.minutes(1)))
    func timeoutStopsHelper() async {
        let start = ContinuousClock.now
        let result = await Task.detached {
            ProcessRunner.run(executableURL: URL(filePath: "/bin/sleep"), arguments: ["10"], timeout: 0.15)
        }.value
        #expect(result.status == -1)
        #expect(result.error == "Browser operation timed out.")
        #expect(start.duration(to: .now) < .seconds(3))
    }

    @Test(.timeLimit(.minutes(1)))
    func timeoutStillStopsHelperAfterItClosesBothStreams() async {
        let start = ContinuousClock.now
        let result = await Task.detached {
            ProcessRunner.run(
                executableURL: URL(filePath: "/bin/sh"),
                arguments: ["-c", "exec 1>&- 2>&-; exec sleep 10"], timeout: 0.15
            )
        }.value
        #expect(result.status == -1)
        #expect(result.error == "Browser operation timed out.")
        #expect(start.duration(to: .now) < .seconds(3))
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellationStopsHelper() async throws {
        let task = Task.detached {
            ProcessRunner.run(executableURL: URL(filePath: "/bin/sleep"), arguments: ["10"])
        }
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()
        let result = await task.value
        #expect(result.status == -1)
        #expect(result.error == "Browser operation cancelled.")
    }

    @Test
    func reportsLaunchFailure() {
        let result = ProcessRunner.run(executableURL: URL(filePath: "/does-not-exist-tabsmanager"), arguments: [])
        #expect(result.status == -1)
        #expect(!result.error.isEmpty)
    }
}
