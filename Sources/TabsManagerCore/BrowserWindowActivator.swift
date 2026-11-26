import AppKit
import ApplicationServices
import Darwin

/// App activation alone does not select a specific window's Space. Keep the
/// WindowServer compatibility code here, shared by every supported browser.
enum BrowserWindowActivator {
    /// No window matched the title read when the tab was selected. The page may have
    /// changed its title since, so the caller can read it again and retry once.
    struct Unresolved: LocalizedError {
        let error: BrowserAutomationError
        var errorDescription: String? { error.localizedDescription }
    }

    @MainActor
    static func activate(
        browser: BrowserID, target: BrowserWindowTarget, diagnostic: inout TabActivationDiagnostic
    ) async throws {
        diagnostic.beginStage("resolve-window")
        func failure(_ message: String) -> BrowserAutomationError {
            .activationFailed(browser: browser, message: message)
        }

        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: browser.bundleIdentifier)
        guard apps.count == 1, let app = apps.first else {
            throw failure("Could not identify the running browser. Refresh Open Tabs and try again.")
        }
        // Load optional private symbols dynamically so a macOS change produces
        // a recoverable error instead of preventing TabsManager from launching.
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY) else {
            throw failure("This macOS version does not provide window activation across Desktops.")
        }
        defer { dlclose(library) }
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)
        var matchedID: CGWindowID?
        var matchedElement: AXUIElement?
        // Selecting a tab or restoring its window can publish the new title and
        // geometry asynchronously. Give WindowServer a short, bounded retry.
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        for _ in 0..<10 {
            try Task.checkCancellation()
            diagnostic.windowLookupAttempts += 1
            let snapshot = BrowserWindowInventory.read(pid: app.processIdentifier)
            diagnostic.accessibilityReadStatus = snapshot.status.rawValue
            diagnostic.record(target: target, rows: snapshot.rows, browserName: browser.displayName)
            diagnostic.mainWindowID = snapshot.mainWindowID
            if let byTitle = target.windowID(in: snapshot.rows, pid: app.processIdentifier, browserName: browser.displayName) {
                matchedID = byTitle
                diagnostic.matchedBy = "title"
            } else if let main = target.mainWindowID(snapshot.mainWindowID, in: snapshot.rows) {
                matchedID = main
                diagnostic.matchedBy = "main-window"
            } else {
                matchedID = nil
            }
            matchedElement = matchedID.flatMap { snapshot.elements[$0] }
            if matchedID != nil || ContinuousClock.now >= deadline { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        guard let windowID = matchedID else {
            throw Unresolved(error: failure("Could not uniquely identify the selected browser window. Refresh Open Tabs and try again."))
        }
        diagnostic.selectedWindowID = windowID
        diagnostic.beginStage("load-activation-api")
        guard let processSymbol = dlsym(defaultHandle, "GetProcessForPID"),
              let frontSymbol = dlsym(library, "_SLPSSetFrontProcessWithOptions"),
              let eventSymbol = dlsym(library, "SLPSPostEventRecordTo") else {
            throw failure("This macOS version does not provide window activation across Desktops.")
        }
        let getProcess = unsafeBitCast(processSymbol, to: (@convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> Int32).self)
        let front = unsafeBitCast(frontSymbol, to: (@convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> Int32).self)
        let post = unsafeBitCast(eventSymbol, to: (@convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> Int32).self)
        var process = ProcessSerialNumber()
        diagnostic.beginStage("front-window")
        let processStatus = getProcess(app.processIdentifier, &process)
        diagnostic.processStatus = processStatus
        guard processStatus == 0 else {
            throw failure("The browser is no longer running. Refresh Open Tabs.")
        }
        app.unhide()
        let frontStatus = front(&process, windowID, 0x200)
        diagnostic.frontStatus = frontStatus
        guard frontStatus == 0 else {
            throw failure("macOS could not bring the selected window forward.")
        }
        diagnostic.beginStage("focus-window")
        var event = focusEvent(windowID: windowID)
        let focusStatus = post(&process, &event)
        diagnostic.focusStatus = focusStatus
        guard focusStatus == 0 else {
            throw failure("macOS could not focus the selected window.")
        }

        if let matchedElement {
            diagnostic.beginStage("raise-window")
            diagnostic.raiseStatus = AXUIElementPerformAction(matchedElement, kAXRaiseAction as CFString).rawValue
        }
        diagnostic.beginStage("verify-desktop")
        // Allow the Space transition to finish, but never report silent success
        // just because WindowServer accepted the request.
        for _ in 0..<20 {
            try Task.checkCancellation()
            diagnostic.desktopVerificationAttempts += 1
            let visible = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
            diagnostic.browserActive = app.isActive
            diagnostic.focusedWindowID = BrowserWindowInventory.focusedWindowID(pid: app.processIdentifier)
            diagnostic.windowVisible = visible.contains(where: {
                ($0[kCGWindowNumber as String] as? NSNumber)?.uint32Value == windowID
            })
            if diagnostic.browserActive == true && diagnostic.windowVisible == true
                && diagnostic.focusedWindowID == windowID { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw failure("macOS did not switch to the selected window’s Desktop. Please try again.")
    }

    static func focusEvent(windowID: CGWindowID) -> [UInt8] {
        // WindowServer's make-key event. Use a padded buffer and a point far
        // outside the content. A down event only cannot activate a page control.
        // Layout reference: AltTab's SkyLight.framework.swift / CGSEventRecord.
        var bytes = [UInt8](repeating: 0, count: 0x100)
        bytes[0x04] = 0xf8
        bytes[0x08] = 0x01
        bytes[0x3a] = 0x10
        var id = windowID
        var point = CGPoint(x: 300_000, y: 300_000)
        withUnsafeBytes(of: &id) { bytes.replaceSubrange(0x3c..<0x40, with: $0) }
        withUnsafeBytes(of: &point) { bytes.replaceSubrange(0x20..<0x30, with: $0) }
        return bytes
    }
}
