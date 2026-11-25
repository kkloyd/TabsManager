import AppKit
import SwiftUI

/// Menu bar commands. Every action goes through the model, so destructive ones show
/// the same confirmation as the toolbar. Items are enabled from selection state.
struct TabsManagerCommands: Commands {
    let model: AppModel
    @FocusedValue(\.focusSearchAction) private var focusSearchAction

    var body: some Commands {
        CommandGroup(after: .textEditing) {
            Button("Find") { focusSearchAction?() }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(focusSearchAction == nil)
        }

        CommandGroup(before: .sidebar) {
            Button("Quick Switcher") { AppServices.shared.quickSwitcher.show() }
            Divider()
            Button("Open Tabs") { model.section = .active }
                .keyboardShortcut("1", modifiers: .command)
            Button("Tab Shelf") { model.section = .archived }
                .keyboardShortcut("2", modifiers: .command)
            Divider()
            Button("Group by Window") { model.openGrouping = .window }
                .keyboardShortcut("1", modifiers: [.command, .option])
                .disabled(model.section != .active)
            Button("Group by Website") { model.openGrouping = .website }
                .keyboardShortcut("2", modifiers: [.command, .option])
                .disabled(model.section != .active)
            Divider()
            Button("Refresh") { Task { await model.refreshTabs() } }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.section != .active || model.isRefreshing)
            Divider()
        }

        CommandMenu("Tabs") {
            if model.section == .active {
                openTabsItems
            } else {
                shelfItems
            }
        }
    }

    @ViewBuilder
    private var openTabsItems: some View {
        let hasSelection = model.selectedOpenCount > 0

        Button("Show Tab") {
            if model.selectedOpenCount == 1, let id = model.selectedOpenTabIDs.first,
               let tab = model.openTab(id: id) {
                Task { await model.showTab(tab) }
            }
        }
        .disabled(model.selectedOpenCount != 1)

        Divider()

        Button("Save Snapshot") { Task { await model.saveSelectedSnapshot() } }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(!hasSelection)
        Button("Hibernate…") { model.requestHibernateSelected() }
            .keyboardShortcut("h", modifiers: [.command, .shift])
            .disabled(!hasSelection)
        Button("Close Tabs…") {
            performUnlessEditingText { model.requestCloseSelected() }
        }
        .keyboardShortcut(.delete, modifiers: .command)
        .disabled(!hasSelection)

        Divider()

        Button("Select Duplicates") { model.selectDuplicateOpenTabs() }
            .keyboardShortcut("d", modifiers: .command)
        Button("Select Background Tabs") { model.selectBackgroundTabs() }
            .keyboardShortcut("b", modifiers: [.command, .shift])
        Button("Clear Selection") { model.clearOpenSelection() }
            .disabled(!hasSelection)

        Divider()

        sharedItems(hasSelection: hasSelection)
    }

    @ViewBuilder
    private var shelfItems: some View {
        let hasSelection = model.selectedArchivedCount > 0

        Button("Restore") { Task { await model.restoreSelectedTabs() } }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(!hasSelection)
        Button("Open & Remove…") { model.requestOpenAndRemoveSelected() }
            .keyboardShortcut("o", modifiers: [.command, .option])
            .disabled(!hasSelection)
        Button("Delete Records…") {
            performUnlessEditingText { model.requestDeleteRecordsSelected() }
        }
        .keyboardShortcut(.delete, modifiers: .command)
        .disabled(!hasSelection)

        Divider()

        Button("Clear Selection") { model.clearArchivedSelection() }
            .disabled(!hasSelection)

        Divider()

        sharedItems(hasSelection: hasSelection)
    }

    @ViewBuilder
    private func sharedItems(hasSelection: Bool) -> some View {
        Button("Copy URLs") {
            model.copyURLs(
                model.section == .active ? model.selectedOpenURLs : model.selectedArchivedURLs
            )
        }
        .keyboardShortcut("c", modifiers: [.command, .shift])
        .disabled(!hasSelection)
        Button("Open with Velja…") { model.requestOpenWithVeljaSelected() }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            .disabled(!hasSelection || model.isOpeningWithVelja)
    }

    /// Menu key equivalents win over the text field, so ⌘⌫ must still delete text while editing.
    @MainActor
    private func performUnlessEditingText(_ action: () -> Void) {
        if let editor = NSApp.keyWindow?.firstResponder as? NSTextView {
            editor.deleteToBeginningOfLine(nil)
        } else {
            action()
        }
    }
}
