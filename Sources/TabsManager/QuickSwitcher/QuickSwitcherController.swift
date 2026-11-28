import AppKit
import SwiftUI
import TabsManagerCore

/// Non-activating, so it floats over the current app without switching away from it.
final class QuickSwitcherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class QuickSwitcherController: NSObject, NSWindowDelegate {
    static let size = NSSize(width: 680, height: 420)

    private let model: AppModel
    private let state: QuickSwitcherState
    private let showMainWindow: @MainActor () -> Void
    private var panel: QuickSwitcherPanel?
    private var keyMonitor: Any?

    init(model: AppModel, showMainWindow: @escaping @MainActor () -> Void) {
        self.model = model
        state = QuickSwitcherState(model: model)
        self.showMainWindow = showMainWindow
        super.init()
    }

    func toggle() {
        if panel?.isVisible == true {
            hide()
        } else {
            show()
        }
    }

    func show() {
        state.reset()
        let panel = panel ?? makePanel()
        self.panel = panel

        let host = NSHostingView(rootView: QuickSwitcherView(
            state: state, model: model,
            activate: { [weak self] in self?.perform(.primary) }
        ))
        host.sizingOptions = []
        panel.contentView = host
        position(panel)
        panel.orderFrontRegardless()
        panel.makeKey()
        installKeyMonitor()

        // Cached results are already shown; these update them when they land.
        Task { await model.ensureArchiveLoaded() }
        Task { await model.refreshTabs() }
    }

    func hide() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        panel?.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    private func makePanel() -> QuickSwitcherPanel {
        let panel = QuickSwitcherPanel(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        panel.title = "Quick Switcher"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.delegate = self
        return panel
    }

    /// On the screen with the mouse, centred, in the upper part.
    private func position(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        panel.setFrame(
            NSRect(
                x: area.midX - Self.size.width / 2,
                y: area.maxY - area.height * 0.2 - Self.size.height,
                width: Self.size.width, height: Self.size.height
            ),
            display: true
        )
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            // Let an input method finish composing before we react to Return or arrows.
            if (self.panel?.firstResponder as? NSTextView)?.hasMarkedText() == true { return event }

            let key = QuickSwitcherKey(keyCode: event.keyCode, modifiers: event.modifierFlags)
            if key == .typing { return event }
            // Holding Return must not hibernate tab after tab.
            if event.isARepeat, [.primary, .secondary, .tertiary].contains(key) { return nil }
            self.perform(key)
            return nil
        }
    }

    private func perform(_ key: QuickSwitcherKey) {
        switch key {
        case .close: hide()
        case .up: state.move(by: -1)
        case .down: state.move(by: 1)
        case .toggleMode: state.toggleMode()
        case .primary: openSelected()
        case .secondary: saveOrOpenAndRemove()
        case .tertiary: hibernateSelected()
        case .copyURL: copySelected()
        case .typing, .ignore: break
        }
    }

    /// Return: show the open tab, or restore the saved record.
    private func openSelected() {
        guard !state.isBusy, let item = state.selected else { return }
        let mode = state.mode
        hide()
        run { [model] in
            switch mode {
            case .open:
                if let tab = model.openTab(id: item.id) { await model.showTab(tab) }
            case .shelf:
                await model.restore(ids: [item.id])
            }
            return nil
        }
    }

    /// ⌘Return: save the open tab, or open the record and remove it.
    private func saveOrOpenAndRemove() {
        guard !state.isBusy, let item = state.selected else { return }
        switch state.mode {
        case .open:
            run { [model] in
                await model.saveSnapshot(ids: [item.id])
                return "Saved"
            }
        case .shelf:
            hide()
            run { [model] in
                // Ask first only when this would launch a closed browser.
                if let record = model.archivedTabs.first(where: { $0.id == item.id }),
                   !model.browsersToLaunch([record]).isEmpty {
                    model.requestOpenAndRemove(ids: [item.id])
                } else {
                    await model.openAndRemove(ids: [item.id])
                }
                return nil
            }
        }
    }

    /// ⌥Return: save then close one open tab.
    private func hibernateSelected() {
        guard !state.isBusy, state.mode == .open, let item = state.selected else { return }
        state.flash = "Hibernating…"
        run { [model] in
            // If the tab changed, the model raises an alert and run() shows the main window.
            await model.hibernate(ids: [item.id]) ? "Hibernated" : nil
        }
    }

    private func copySelected() {
        guard let item = state.selected else { return }
        let previousAlert = model.alert?.id
        model.copyURL(item.url)
        if model.alert?.id == previousAlert { flash("Copied") }
    }

    /// Runs one action at a time. A new error brings up the main window, where alerts live.
    private func run(_ action: @escaping @MainActor () async -> String?) {
        state.isBusy = true
        let previousAlert = model.alert?.id
        Task {
            let message = await action()
            state.isBusy = false
            state.reload()
            // Alerts and confirmations (such as launching a closed browser) show in the main window.
            if (model.alert.map { $0.id != previousAlert } ?? false) || model.pendingConfirmation != nil {
                hide()
                showMainWindow()
            } else if let message {
                flash(message)
            }
        }
    }

    private func flash(_ message: String) {
        state.flash = message
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if state.flash == message { state.flash = nil }
        }
    }
}
