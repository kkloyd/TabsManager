import AppKit

/// What a key press means while the Quick Switcher is open.
enum QuickSwitcherKey: Equatable {
    case close, up, down, toggleMode
    case primary, secondary, tertiary
    case copyURL
    /// Leave it to the search field.
    case typing
    /// Eat it, so a main-window menu shortcut cannot act behind the panel.
    case ignore

    /// Key codes are physical positions, so this also works with non-Latin layouts.
    init(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) {
        let flags = modifiers.intersection([.command, .option, .shift, .control])
        // ⌘A C V X Z Q , Delete ← →
        let editingKeys: Set<UInt16> = [0, 8, 9, 7, 6, 12, 43, 51, 123, 124]

        switch keyCode {
        case 53: self = .close
        case 126 where flags.isEmpty: self = .up
        case 125 where flags.isEmpty: self = .down
        case 48 where flags.isEmpty || flags == .shift: self = .toggleMode
        case 36, 76:
            if flags.isEmpty {
                self = .primary
            } else if flags == .command {
                self = .secondary
            } else if flags == .option {
                self = .tertiary
            } else {
                self = .ignore
            }
        case 8 where flags == [.command, .shift]: self = .copyURL
        case 13 where flags == .command: self = .close // ⌘W
        default:
            if flags.contains(.command) {
                self = editingKeys.contains(keyCode) ? .typing : .ignore
            } else {
                self = .typing
            }
        }
    }
}
