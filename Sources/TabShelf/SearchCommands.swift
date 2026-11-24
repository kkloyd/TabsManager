import SwiftUI

struct SearchCommands: Commands {
    @FocusedValue(\.focusSearchAction) private var focusSearchAction

    var body: some Commands {
        CommandGroup(after: .textEditing) {
            Button("Find", action: focusSearch)
                .keyboardShortcut("f", modifiers: .command)
                .disabled(focusSearchAction == nil)
        }
    }

    private func focusSearch() {
        focusSearchAction?()
    }
}
