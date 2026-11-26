import ApplicationServices
import Foundation

/// A bounded, local report. Never serialize tab URLs, titles, or script output.
struct TabActivationDiagnostic: Encodable, Sendable {
    struct Window: Encodable, Sendable {
        let id: UInt32
        let bounds: [Double]?
        let titleLength: Int?
        /// Where the tab title starts inside the window title (characters), nil if absent.
        /// Shows the browser's title format without recording any title text.
        var tabTitleOffset: Int? = nil
        let matchesBounds: Bool
        let matchesTitle: Bool
        let onScreen: Bool
    }

    let timestamp = Date()
    let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    let systemVersion = ProcessInfo.processInfo.operatingSystemVersionString
    let browser: String
    let accessibilityAllowed: Bool
    let screenRecordingAllowed: Bool
    var stage = "permission"
    var outcome = "failed"
    var scriptStatus: Int32?
    var targetBounds: [Double]?
    var targetTitleLength: Int?
    var targetTabTitleLength: Int?
    var windows: [Window] = []
    var accessibilityReadStatus: Int32?
    var selectedWindowID: UInt32?
    var focusedWindowID: UInt32?
    var processStatus: Int32?
    var frontStatus: Int32?
    var focusStatus: Int32?
    var raiseStatus: Int32?
    var browserActive: Bool?
    var windowVisible: Bool?
    var timingsMilliseconds: [String: Double] = [:]
    var windowLookupAttempts = 0
    var mainWindowID: UInt32?
    /// "title", "main-window", or nil before a window was found.
    var matchedBy: String?
    var desktopVerificationAttempts = 0

    private let started = ContinuousClock.now
    private var stageStarted: ContinuousClock.Instant

    private enum CodingKeys: String, CodingKey {
        case timestamp, appVersion, systemVersion, browser, accessibilityAllowed, screenRecordingAllowed
        case stage, outcome, scriptStatus, targetBounds, targetTitleLength, targetTabTitleLength, windows
        case accessibilityReadStatus, selectedWindowID, focusedWindowID, processStatus, frontStatus
        case focusStatus, raiseStatus, browserActive, windowVisible, timingsMilliseconds
        case windowLookupAttempts, desktopVerificationAttempts, mainWindowID, matchedBy
    }

    init(browser: BrowserID) {
        stageStarted = started
        self.browser = browser.bundleIdentifier
        accessibilityAllowed = AXIsProcessTrusted()
        screenRecordingAllowed = CGPreflightScreenCaptureAccess()
    }

    mutating func beginStage(_ name: String) {
        let now = ContinuousClock.now
        recordStage(until: now)
        stage = name
        stageStarted = now
    }

    mutating func finishTiming() {
        let now = ContinuousClock.now
        recordStage(until: now)
        timingsMilliseconds["total"] = Self.milliseconds(started.duration(to: now))
        stageStarted = now
    }

    private mutating func recordStage(until now: ContinuousClock.Instant) {
        timingsMilliseconds[stage, default: 0] += Self.milliseconds(stageStarted.duration(to: now))
    }

    private static func milliseconds(_ duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) * 1_000 + Double(parts.attoseconds) / 1_000_000_000_000_000
    }

    mutating func record(target: BrowserWindowTarget, rows: [[String: Any]], browserName: String? = nil) {
        targetBounds = Self.coordinates(target.bounds)
        targetTitleLength = target.title.count
        targetTabTitleLength = target.tabTitle?.count
        windows = rows.compactMap { row in
            guard let id = row[kCGWindowNumber as String] as? NSNumber else { return nil }
            let bounds = (row[kCGWindowBounds as String] as? NSDictionary).flatMap {
                CGRect(dictionaryRepresentation: $0)
            }
            let title = row[kCGWindowName as String] as? String
            let tabTitle = target.tabTitle.map(BrowserWindowTarget.normalized) ?? ""
            let offset = title.flatMap { title -> Int? in
                guard !tabTitle.isEmpty, let range = title.range(of: tabTitle) else { return nil }
                return title.distance(from: title.startIndex, to: range.lowerBound)
            }
            return Window(
                id: id.uint32Value, bounds: bounds.map(Self.coordinates), titleLength: title?.count,
                tabTitleOffset: offset,
                matchesBounds: bounds.map(target.matchesBounds) ?? false,
                matchesTitle: title.map { target.matchesTitle($0, browserName: browserName) } ?? false,
                onScreen: row[kCGWindowIsOnscreen as String] as? Bool ?? false
            )
        }
    }

    @discardableResult
    func save(directory: URL = URL.applicationSupportDirectory
        .appending(path: "TabsManager/Logs", directoryHint: .isDirectory)) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "show-tab.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        // Keep only the latest attempt, including success, to avoid stale reports.
        try encoder.encode(self).write(to: url, options: .atomic)
        return url
    }

    private static func coordinates(_ rect: CGRect) -> [Double] {
        [rect.minX, rect.minY, rect.width, rect.height]
    }
}

public struct TabActivationFailure: LocalizedError, Sendable {
    public let diagnosticURL: URL?
    public let needsAccessibility: Bool
    let message: String

    public var errorDescription: String? {
        message + (diagnosticURL == nil ? "\nThe diagnostic log could not be saved." : "\nA diagnostic log was saved locally.")
    }
}
