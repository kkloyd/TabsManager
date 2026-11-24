import SwiftUI

struct SearchToolbarField: NSViewRepresentable {
    @Binding var text: String
    let prompt: String
    let focusRequest: Int
    var onMoveDown: () -> Void = {}
    var onSubmit: () -> Void = {}
    /// Called by Esc when the field is already empty.
    var onCancel: () -> Void = {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.delegate = context.coordinator
        field.placeholderString = prompt
        field.sendsSearchStringImmediately = true
        field.setAccessibilityLabel(prompt)
        field.toolTip = "Search (⌘F). ↓ jumps to results, Return opens the top result, Esc clears. Filters: b: browser, d: site, w: window, is:active, is:dup, is:yt, -word to exclude, \"quoted phrase\""
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.required, for: .horizontal)
        return field
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: NSSearchField,
        context: Context
    ) -> CGSize? {
        CGSize(
            width: proposal.width ?? Design.searchPreferredWidth,
            height: nsView.intrinsicContentSize.height
        )
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            field.stringValue = text
        }
        guard context.coordinator.lastFocusRequest != focusRequest else { return }

        context.coordinator.lastFocusRequest = focusRequest
        Task { @MainActor in
            await Task.yield()
            field.window?.makeFirstResponder(field)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: SearchToolbarField
        var lastFocusRequest: Int

        init(parent: SearchToolbarField) {
            self.parent = parent
            lastFocusRequest = parent.focusRequest
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy selector: Selector
        ) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)):
                parent.onMoveDown()
                return true
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                if textView.string.isEmpty {
                    parent.onCancel()
                } else {
                    // Clear explicitly so the bound text updates immediately.
                    (control as? NSSearchField)?.stringValue = ""
                    parent.text = ""
                }
                return true
            default:
                return false
            }
        }
    }
}
