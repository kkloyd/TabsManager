import Carbon.HIToolbox
import Observation

struct HotKeyCombo: Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
}

enum HotKeyPreset: String, CaseIterable, Identifiable {
    case optionSpace
    case controlOptionSpace
    case optionCommandT
    case off

    var id: Self { self }

    var title: String {
        switch self {
        case .optionSpace: "⌥Space"
        case .controlOptionSpace: "⌃⌥Space"
        case .optionCommandT: "⌥⌘T"
        case .off: "Off"
        }
    }

    var combo: HotKeyCombo? {
        switch self {
        case .optionSpace:
            HotKeyCombo(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey))
        case .controlOptionSpace:
            HotKeyCombo(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey))
        case .optionCommandT:
            HotKeyCombo(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(optionKey | cmdKey))
        case .off:
            nil
        }
    }
}

/// One system-wide hotkey. Carbon is still the only API for this that needs no permission.
@MainActor
@Observable
final class GlobalHotKey {
    private static let defaultsKey = "quickSwitcherHotKey"
    @ObservationIgnored private static var action: (@MainActor () -> Void)?
    @ObservationIgnored private static var isHandlerInstalled = false

    var preset: HotKeyPreset {
        didSet {
            UserDefaults.standard.set(preset.rawValue, forKey: Self.defaultsKey)
            register()
        }
    }
    private(set) var registrationFailed = false
    @ObservationIgnored private var reference: EventHotKeyRef?

    init() {
        preset = HotKeyPreset(
            rawValue: UserDefaults.standard.string(forKey: Self.defaultsKey) ?? ""
        ) ?? .optionSpace
    }

    func start(action: @escaping @MainActor () -> Void) {
        Self.action = action
        register()
    }

    private func register() {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        registrationFailed = false
        guard let combo = preset.combo else { return }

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
