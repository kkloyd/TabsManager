import AppKit
import ApplicationServices
import Darwin

enum BrowserWindowInventory {
    struct Snapshot {
        let rows: [[String: Any]]
        let elements: [CGWindowID: AXUIElement]
        let status: AXError
        /// The browser's main window. AppleScript makes the selected tab's window main.
        var mainWindowID: CGWindowID? = nil
    }

    /// WindowServer exposes bounds across Spaces, but hides titles without
    /// Screen Recording. Accessibility supplies titles and actual native IDs.
    static func read(pid: pid_t) -> Snapshot {
        let rows = (CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []).filter {
            ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid
                && ($0[kCGWindowLayer as String] as? NSNumber)?.intValue == 0
        }
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow") else {
            return Snapshot(rows: rows, elements: [:], status: .notImplemented)
        }
        let getID = unsafeBitCast(symbol, to: (@convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError).self)
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        // Some apps limit AXWindows to the current Space. After AppleScript
        // orders the target first, the main/focused attributes can expose it.
        let keys = [kAXWindowsAttribute, kAXFocusedWindowAttribute, kAXMainWindowAttribute]
        var values: CFArray?
        let status = AXUIElementCopyMultipleAttributeValues(app, keys as CFArray, [], &values)
        guard status == .success, let attributes = values as? [CFTypeRef] else {
            return Snapshot(rows: rows, elements: [:], status: status)
        }
        var windows: [AXUIElement] = []
        for value in attributes {
            if CFGetTypeID(value) == CFArrayGetTypeID() {
                windows += value as? [AXUIElement] ?? []
            } else if CFGetTypeID(value) == AXUIElementGetTypeID() {
                windows.append(value as! AXUIElement)
            }
        }
        var mainWindowID: CGWindowID?
        if attributes.count == 3, CFGetTypeID(attributes[2]) == AXUIElementGetTypeID() {
            var id: CGWindowID = 0
            if getID(attributes[2] as! AXUIElement, &id) == .success, id != 0 { mainWindowID = id }
        }
        var elements: [CGWindowID: AXUIElement] = [:]
        var titles: [CGWindowID: String] = [:]
        for window in windows {
            AXUIElementSetMessagingTimeout(window, 0.2)
            var id: CGWindowID = 0
            guard getID(window, &id) == .success, id != 0, elements[id] == nil else { continue }
            elements[id] = window
            var title: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title) == .success,
               let title = title as? String, !title.isEmpty {
                titles[id] = title
            }
        }
        return Snapshot(rows: rows.map { row in
            var row = row
            if (row[kCGWindowName as String] as? String)?.isEmpty != false,
               let id = row[kCGWindowNumber as String] as? NSNumber, let title = titles[id.uint32Value] {
                row[kCGWindowName as String] = title
            }
            return row
        }, elements: elements, status: status, mainWindowID: mainWindowID)
    }

    static func focusedWindowID(pid: pid_t) -> CGWindowID? {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow") else { return nil }
        let getID = unsafeBitCast(symbol, to: (@convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError).self)
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        var id: CGWindowID = 0
        return getID(value as! AXUIElement, &id) == .success && id != 0 ? id : nil
    }
}
