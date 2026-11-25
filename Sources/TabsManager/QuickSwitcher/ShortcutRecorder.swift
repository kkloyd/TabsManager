import AppKit
import SwiftUI

/// Click, then press the new shortcut. Esc cancels. The old shortcut is paused meanwhile.
struct ShortcutRecorder: View {
    @Bindable var hotKey: GlobalHotKey
    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var rejected = false

    var body: some View {
        HStack {
            Button(buttonTitle) {
                isRecording ? stop() : start()
            }
            .frame(minWidth: 140)
            if hotKey.combo != nil, !isRecording {
                Button("Turn Off") { hotKey.combo = nil }
            }
        }
        .onDisappear { stop() }
        .help(isRecording ? "Press the new shortcut, or Esc to cancel" : "Click to record a new shortcut")
    }

    private var buttonTitle: String {
        if isRecording { return rejected ? "Add ⌘, ⌥ or ⌃…" : "Press shortcut…" }
        return hotKey.combo?.title ?? "Record Shortcut"
    }

    private func start() {
        rejected = false
        isRecording = true
        hotKey.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == 53 /* Esc */ {
                stop()
            } else if let combo = HotKeyCombo(keyCode: event.keyCode, flags: event.modifierFlags) {
                hotKey.combo = combo
                stop()
            } else {
                rejected = true
                NSSound.beep()
            }
            return nil // swallowed: nothing else reacts while recording
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard isRecording else { return }
        isRecording = false
        hotKey.resume()
    }
}
