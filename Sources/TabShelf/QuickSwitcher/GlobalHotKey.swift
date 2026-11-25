import AppKit
import Carbon.HIToolbox
import Observation

/// A key plus Carbon modifier flags, as RegisterEventHotKey wants them.
struct HotKeyCombo: Equatable {
    let keyCode: UInt32
    let modifiers: UInt32

    static let optionSpace = HotKeyCombo(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey))

    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17",
        kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]
    private static let namedKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]
    /// Keys that never make a shortcut on their own: modifiers and Escape (cancels recording).
    private static let rejectedKeys: Set<Int> = [
        kVK_Escape, kVK_Command, kVK_RightCommand, kVK_Shift, kVK_RightShift, kVK_Option,
        kVK_RightOption, kVK_Control, kVK_RightControl, kVK_CapsLock, kVK_Function,
    ]

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// A recorded key press. Needs ⌘, ⌥ or ⌃ (⇧ alone would steal typing), except F-keys.
    init?(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        let code = Int(keyCode)
        guard !Self.rejectedKeys.contains(code) else { return nil }
        let flags = flags.intersection(.deviceIndependentFlagsMask)
        guard !flags.isDisjoint(with: [.command, .option, .control]) || Self.functionKeys[code] != nil
        else { return nil }
        var carbon = 0
        if flags.contains(.command) { carbon |= cmdKey }
        if flags.contains(.option) { carbon |= optionKey }
        if flags.contains(.control) { carbon |= controlKey }
        if flags.contains(.shift) { carbon |= shiftKey }
        self.init(keyCode: UInt32(keyCode), modifiers: UInt32(carbon))
    }

    /// "keyCode:modifiers", stored in UserDefaults.
    var storageValue: String { "\(keyCode):\(modifiers)" }

    init?(storageValue: String) {
        let parts = storageValue.split(separator: ":").compactMap { UInt32($0) }
        guard parts.count == 2 else { return nil }
        self.init(keyCode: parts[0], modifiers: parts[1])
    }

    /// Shown in Settings and the menu bar, e.g. "⌥Space" or "⌃⌥⌘K".
    var title: String {
        let mods = Int(modifiers)
        var text = ""
        if mods & controlKey != 0 { text += "⌃" }
        if mods & optionKey != 0 { text += "⌥" }
        if mods & shiftKey != 0 { text += "⇧" }
        if mods & cmdKey != 0 { text += "⌘" }
        return text + keyName
    }

    private var keyName: String {
        let code = Int(keyCode)
        if let name = Self.namedKeys[code] ?? Self.functionKeys[code] { return name }
        return Self.character(for: UInt16(keyCode)) ?? "Key \(keyCode)"
    }

    /// The key's character on the current Latin layout, so a Russian layout still shows "T".
    private static func character(for keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer -> String? in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self)
            else { return nil }
            var deadKeys: UInt32 = 0
            var length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(
                layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, chars.count, &length, &chars
            )
            guard status == noErr, length > 0 else { return nil }
            let text = String(utf16CodeUnits: chars, count: length).uppercased()
            return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
        }
    }
}

/// One system-wide hotkey. Carbon is still the only API for this that needs no permission.
@MainActor
@Observable
final class GlobalHotKey {
    private static let defaultsKey = "quickSwitcherShortcut"
    /// Builds before 32 stored one of three presets under this key.
    private static let legacyPresetKey = "quickSwitcherHotKey"
    private static let offValue = "off"
    @ObservationIgnored private static var action: (@MainActor () -> Void)?
    @ObservationIgnored private static var isHandlerInstalled = false

    /// nil means turned off.
    var combo: HotKeyCombo? {
        didSet {
            UserDefaults.standard.set(combo?.storageValue ?? Self.offValue, forKey: Self.defaultsKey)
            register()
        }
    }
    private(set) var registrationFailed = false
    @ObservationIgnored private var reference: EventHotKeyRef?
    /// While Settings records a new shortcut, the old one must not fire.
    @ObservationIgnored private var isSuspended = false

    init(defaults: UserDefaults = .standard) {
        combo = Self.storedCombo(in: defaults)
    }

    static func storedCombo(in defaults: UserDefaults) -> HotKeyCombo? {
        if let value = defaults.string(forKey: defaultsKey) {
            return value == offValue ? nil : HotKeyCombo(storageValue: value) ?? .optionSpace
        }
        switch defaults.string(forKey: legacyPresetKey) {
        case "off": return nil
        case "controlOptionSpace":
            return HotKeyCombo(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey))
        case "optionCommandT":
            return HotKeyCombo(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(optionKey | cmdKey))
        default: return .optionSpace
        }
    }

    func start(action: @escaping @MainActor () -> Void) {
        Self.action = action
        register()
    }

    func suspend() {
        isSuspended = true
        register()
    }

    func resume() {
        isSuspended = false
        register()
    }

    private func register() {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        registrationFailed = false
        guard let combo, !isSuspended, Self.action != nil else { return }

        installHandlerIfNeeded()
        let identifier = EventHotKeyID(signature: 0x5453_4846 /* TSHF */, id: 1)
        let status = RegisterEventHotKey(
            combo.keyCode, combo.modifiers, identifier, GetApplicationEventTarget(), 0, &reference
        )
        registrationFailed = status != noErr
    }

    private func installHandlerIfNeeded() {
        guard !Self.isHandlerInstalled else { return }
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            Task { @MainActor in GlobalHotKey.action?() }
            return noErr
        }, 1, &spec, nil, nil)
        Self.isHandlerInstalled = status == noErr
    }
}
