import SwiftUI

struct SearchToolbarItem: View {
    @Binding var text: String
    let prompt: String
    let focusRequest: Int
    var onMoveDown: () -> Void = {}
    var onSubmit: () -> Void = {}
    var onCancel: () -> Void = {}
    @State private var windowWidth = NSScreen.main?.visibleFrame.width ?? 1_080

    var body: some View {
        SearchToolbarField(
            text: $text,
            prompt: prompt,
            focusRequest: focusRequest,
            onMoveDown: onMoveDown,
            onSubmit: onSubmit,
            onCancel: onCancel
        )
        .frame(width: searchWidth)
        .onAppear(perform: updateWindowWidth)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
            notification in
            guard let window = notification.object as? NSWindow else { return }
            windowWidth = window.frame.width
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResizeNotification)) {
            notification in
            guard let window = notification.object as? NSWindow, window.isKeyWindow else { return }
            windowWidth = window.frame.width
        }
    }

    private var searchWidth: Double {
        return min(
            Design.searchPreferredWidth,
            max(Design.searchMinimumWidth, windowWidth - Design.searchReservedWidth)
        )
    }

    private func updateWindowWidth() {
        if let window = NSApp.keyWindow {
            windowWidth = window.frame.width
        }
    }
}
