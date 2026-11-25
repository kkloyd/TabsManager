import CoreGraphics
import Foundation
import Testing
@testable import TabsManagerCore

struct TabActivationDiagnosticTests {
    @Test
    func savesMatchingEvidenceWithoutBrowsingContentAndReplacesOldAttempt() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let privateTitle = "Private tab https://example.com/secret?token=private"
        let bounds = CGRect(x: 760, y: 210, width: 1920, height: 1050)
        let target = BrowserWindowTarget(bounds: bounds, title: privateTitle, tabTitle: "Second private title")
        var report = TabActivationDiagnostic(browser: .chrome)
        report.beginStage("resolve-window")
        report.record(target: target, rows: [
            [kCGWindowNumber as String: NSNumber(value: 82),
             kCGWindowBounds as String: bounds.dictionaryRepresentation,
             kCGWindowName as String: privateTitle],
            [kCGWindowNumber as String: NSNumber(value: 92),
             kCGWindowBounds as String: bounds.dictionaryRepresentation]
        ])
        let url = try report.save(directory: directory)
        let data = try Data(contentsOf: url)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(!text.contains(privateTitle))
        #expect(!text.contains("example.com"))
        #expect(!text.contains("Second private title"))
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let windows = try #require(json["windows"] as? [[String: Any]])
        #expect(windows[0]["matchesBounds"] as? Bool == true)
        #expect(windows[0]["matchesTitle"] as? Bool == true)
        #expect(windows[1]["titleLength"] == nil)
        #expect(windows[1]["matchesTitle"] as? Bool == false)

        report.beginStage("verify-desktop")
        report.outcome = "success"
        report.finishTiming()
        #expect(try report.save(directory: directory) == url)
        let latest = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(latest["outcome"] as? String == "success")
        let timings = try #require(latest["timingsMilliseconds"] as? [String: Double])
        let total = try #require(timings["total"])
        let stageSum = timings.filter { $0.key != "total" }.values.reduce(0, +)
        #expect(total > 0)
        #expect(abs(stageSum - total) < 0.001)
        #expect(timings["permission"] != nil)
        #expect(timings["resolve-window"] != nil)
        #expect(timings["verify-desktop"] != nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 1)
    }
}
