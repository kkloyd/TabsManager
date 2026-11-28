# TabsManager — Keyboard & Search Implementation Plan

Target: TabsManager 0.3.17 → 0.4.0. Goal: make TabsManager fast to drive from the keyboard. Find any tab in a few keystrokes, act on it with a shortcut, and reach tabs from anywhere through a global quick switcher.

Baseline (2026-11-23): `swift test` passes 43 tests in 8 suites. The project is not under git. There is no build script; the installed app is `/Applications/TabsManager.app`, ad-hoc signed, bundle ID `com.tabsmanager.app`.

---

## How to use this plan (read first, implementer)

- **Do one phase per session.** Phases are ordered by dependency. Do not start a phase until the previous one is finished and `swift test` passes.
- Kick off each phase with: *"Read IMPLEMENTATION_PLAN.md. Implement Phase N only. Follow its steps and acceptance criteria, run `swift test`, then stop and summarise."*
- **Hard rules**
  - Swift 6 strict concurrency; UI types stay `@MainActor`. Deployment target is macOS 15. Use only APIs available on macOS 15.
  - **No new package dependencies.** The global hotkey is hand-written with Carbon (Phase 8).
  - Do **not** change the AppleScript/activation internals in `TabsManagerCore` (`BrowserAutomation`, `TabActivationScript`, `BrowserWindowActivator`, `ProcessRunner`), except where a phase explicitly says so.
  - Keep every existing safety behavior:
    - Saving always happens before closing.
    - Destructive actions are confirmed. Open & Remove removes records only after every tab opened.
    - Velja batches are confirmed, and the batch is frozen at confirm time.
  - Put pure logic (search, duplicates, matching) in `TabsManagerCore` with unit tests. Keep views thin.
  - Each phase ends with:
    - `swift test` green, with the new tests listed in the phase.
    - `Packaging/TESTING.md` and `README.md` updated for user-visible changes.
    - `CFBundleVersion` bumped in `Packaging/Info.plist`.
- If a SwiftUI API does not behave as described here, use the stated **fallback**. Do not invent a different design.

---

## Target keyboard map (end state)

| Key | Open Tabs | Tab Shelf | Phase |
|---|---|---|---|
| ⌘1 / ⌘2 | Go to Open Tabs / Tab Shelf | same | 4 |
| ⌘F | Focus search | same | exists |
| In search: ↓ | Move focus into list, select first result | same | 3 |
| In search: Return | Show top result | Restore top result | 3 |
| In search: Esc | Clear query; if already empty, focus list | same | 3 |
| ↑ ↓ / ⇧↑ ⇧↓ / ⌘A | Move / extend / select all (native list) | same | 3 |
| Return or double-click | Show Tab (exactly 1 selected) | Restore selected | 3 |
| Esc (in list) | Clear selection | same | 3 |
| ⌘C (list focused), ⇧⌘C (menu) | Copy URL(s) | Copy URL(s) | 3 / 4 |
| ⌘R | Refresh | — | 4 |
| ⌘S | Save Snapshot | — | 4 |
| ⇧⌘H | Hibernate… (confirm) | — | 4 |
| ⌘⌫ | Close Tabs… (confirm) | Delete Records… (confirm) | 4 |
| ⇧⌘O | Open with Velja… (confirm) | same | 4 |
| ⌘O | — | Restore | 4 |
| ⌥⌘O | — | Open & Remove… (confirm) | 4 |
| ⇧⌘B | Select Background Tabs | — | 4 |
| ⌘D | Select Duplicates | — | 5 |
| ⌥⌘1 / ⌥⌘2 | Group by Window / Website | — | 5 |
| ⌘Z | Undo last Save/Hibernate/Close/Delete | same | 6 |
| ⌥Space (global, configurable) | Quick Switcher | Quick Switcher (Tab key switches mode) | 8 |

---

## Phase 0 — Setup (git, install script)

1. `git init`, then add a `.gitignore` containing `.build/`, `.swiftpm/` and `*.app`. Make an initial commit of the current tree, then commit after every phase.
2. Create `Packaging/install.sh` (executable):

   ```sh
   #!/bin/zsh
   set -euo pipefail
   cd "$(dirname "$0")/.."
   swift build -c release
   APP=/Applications/TabsManager.app
   osascript -e 'quit app "TabsManager"' 2>/dev/null || true
   mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
   cp .build/release/TabsManager "$APP/Contents/MacOS/TabsManager"
   cp Packaging/Info.plist "$APP/Contents/Info.plist"
   cp Packaging/TESTING.md "$APP/Contents/Resources/TESTING.md"
   codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
   echo "Installed $(defaults read "$APP/Contents/Info" CFBundleShortVersionString) ($(defaults read "$APP/Contents/Info" CFBundleVersion))"
   ```

3. In the README "Develop" section, add a note: ad-hoc signing (`-`) changes the app's identity on every build, so Accessibility must be re-granted. To avoid that, create a self-signed *Code Signing* certificate named "TabsManager Dev" in Keychain Access → Certificate Assistant, then run `SIGN_IDENTITY="TabsManager Dev" Packaging/install.sh`.

**Accept:** `swift test` passes; `Packaging/install.sh` installs and the app launches.

---

## Phase 1 — Quick fixes (labels, tooltips, clutter)

Files: `ActiveTabsView.swift`, `ArchivedTabsView.swift`, `ArchivedWindowHeader.swift`, `OpenSelectedWithVeljaButton.swift`, `TabURLActions.swift`, `HibernateBanner.swift`, `SidebarView.swift`, `ActiveTabRow.swift`.

1. **Mislabeled destructive button.** In `ActiveTabsView`, the toolbar button "Delete Records" closes browser tabs. Rename it to **"Close Tabs"** with icon `xmark.square` and tooltip "Close selected tabs without saving". The dialog title and message stay as they are.
2. **Tooltips:**
   - `"Open Velja"` → `"Open with Velja"`.
   - `"Open Remove"` → `"Open & Remove"`.
   - Remove `.help(...)` from buttons *inside* `confirmationDialog`s ("Save Close", "Close Tabs", "Open Remove", "Delete Records"); tooltips on dialog buttons are meaningless.
3. **Hibernate banner:**
   - Make it dismissible: add an `xmark` button that sets `@AppStorage("hibernateBannerDismissed") = true`.
   - `ActiveTabsView` shows the banner only when that value is false.
4. **Sidebar:** remove the static "Hibernate available" row. Keep the status message row.
5. **Row URL text:** in `ActiveTabRow`, remove `.textSelection(.enabled)` from the URL `Text`. It conflicts with native row selection in Phase 3, and Copy URL already covers the need.

**Accept:** tests pass. Manual: tooltips read correctly; the banner can be dismissed and stays dismissed after relaunch.

---

## Phase 2 — Search engine (Core) + per-section queries

### 2a. Core: `Sources/TabsManagerCore/TabSearch.swift` (new)

```swift
public protocol SearchableTab {
    var searchTitle: String { get }
    var searchURL: URL { get }
    var searchBrowser: BrowserID { get }
    var searchWindowIndex: Int { get }
    var searchIsActive: Bool { get }
}
```

- `OpenTab` conforms using `windowIndex` and `isActive`.
- `ArchivedTab` conforms using `originalWindowIndex` and `wasActive`.

**`TabSearchQuery`** (`public struct`, `Equatable`): parsed from the raw search string.
- Split on whitespace. Text inside double quotes stays one token.
- A leading `-` on a token means *exclude* (e.g. `-youtube`).
- Recognised filters (case-insensitive key; the value is folded):
  - `b:` / `browser:` — matches `BrowserID.displayName` or `rawValue` by prefix. `b:chr` matches both Chrome and Chromium.
  - `d:` / `site:` — the host contains the value.
  - `w:` / `window:` — window index equals an integer.
  - `is:active`, `is:dup`, `is:yt` (YouTube URL).
- Any other `key:value` token (e.g. `https://…`) is treated as plain text.
- `isEmpty` is true when there are no tokens and no filters.

**Folding:** `s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)`. The existing test requires `cafe` to match `Café`.

**`TabSearchIndexEntry`** (`public struct`): folded title, folded host, folded URL string and folded browser name, computed once per tab. Host comes from `url.host()` with a leading `www.` stripped.

**`TabSearch`** (`public enum`), with these static functions:
- `entry(for: some SearchableTab) -> TabSearchIndexEntry`
- `matches(_ entry:, tab:, query:, duplicateURLs: Set<String>) -> Bool`
  - Every positive text token must match at least one field (title, host, URL, browser name).
  - No excluded token may match any field.
  - All filters must pass.
  - `is:dup` means `duplicateURLs.contains(url.absoluteString)`.
- `score(_ entry:, query:) -> Int`. Sum over positive text tokens of the best field score:

  | Match | Score |
  |---|---|
  | Title starts with token | 120 |
  | Token starts a word in the title (after a space or `-_/.:`) | 90 |
  | Host starts with token | 80 |
  | Title contains token | 50 |
  | Host contains token | 40 |
  | URL contains token | 20 |
  | Browser name contains token | 10 |

- `rank<T: SearchableTab & Identifiable>(_ tabs: [T], entries: [T.ID: TabSearchIndexEntry], query:, duplicateURLs:) -> [T]` — keeps only matches, sorted by score descending, then active first, then original order. Used only by the Quick Switcher (Phase 8). The main lists keep their window/tab order.

### 2b. Core: `Sources/TabsManagerCore/DuplicateFinder.swift` (new)

- `public static func duplicateURLs(in tabs: [some SearchableTab]) -> Set<String>` returns the `absoluteString`s of URLs that occur 2 or more times.
- `public static func extraCopies(in tabs: [OpenTab]) -> Set<OpenTab.ID>` covers, for each duplicated URL, every copy except the one to keep.
  - Keep the active tab if there is one; otherwise keep the lowest `(browser.displayName, windowIndex, tabIndex)`.
  - Used in Phase 5.

### 2c. Model integration (`AppModel.swift`)

- Replace `searchText` with **`openSearchText`** and **`archivedSearchText`**. Each `didSet` re-filters only its own section.
- Keep `@ObservationIgnored` caches:
  - `openSearchIndex: [OpenTab.ID: TabSearchIndexEntry]`, `archivedSearchIndex`.
  - `openDuplicateURLs`, `archivedDuplicateURLs`.
  - Rebuild them inside `rebuildOpenGroups()` / `rebuildArchivedGroups()` (data changes only, never on keystrokes).
  - Parse the query once per change into a cached `TabSearchQuery`.
- `matchesSearch` is replaced by `TabSearch.matches`. The empty-query fast path stays.
- Views:
  - `ActiveTabsView` binds `$model.openSearchText`; `ArchivedTabsView` binds `$model.archivedSearchText`.
  - The `.onChange(of: model.searchText)` scroll-to-top in both `*Content` views watches the section's own property.
  - Search prompt: "Search tabs — b:chrome d:github.com w:2 is:dup".
  - Search field tooltip: "Search (⌘F). Filters: b: browser, d: site, w: window, is:active, is:dup, is:yt, -word to exclude".

### Tests

- New `Tests/TabsManagerCoreTests/TabSearchTests.swift`:
  - Multi-token AND (`github pull` matches "Pull requests" on github.com; `github foo` does not).
  - Quoted phrase.
  - Exclusion.
  - Each filter, including `b:chr` matching two browsers.
  - Unknown `key:` treated as text.
  - Diacritics.
  - `www.` stripping.
  - Ranking order (title-prefix beats URL-only; active breaks ties).
- New `DuplicateFinderTests.swift`: keep-active rule and keep-first rule.
- Update `AppModelPerformanceTests`:
  - `searchText` → `openSearchText` in the open-tab tests.
  - `archivedSearchText` in `archiveCacheTracksLoadDeleteAndRollback`.
  - The "unchanged scan does not invalidate" test must still pass, so the index rebuild must not touch observed properties when data is unchanged.

**Accept:** all tests pass. Manual: typing in Open Tabs does not change the Tab Shelf query, and vice versa.

---

## Phase 3 — Keyboard-driven lists and search ↔ list flow

### 3a. Native list selection

- `ActiveTabsContent`: `List(selection: $model.selectedOpenTabIDs)`. `ArchivedTabsContent`: `List(selection: $model.selectedArchivedTabIDs)`. Add `.tag(tab.id)` on each row.
  - Because `model` is passed as `let model: AppModel`, use `@Bindable var model` in these views.
- Keep the circle button in rows as a **toggle** (adds or removes one item without clearing others) so mouse users keep checkbox behavior. The native row highlight comes for free.
- Remove the per-row `.contextMenu` from `ActiveTabRow` and `ArchivedTabRow`. Replace it with one list-level menu:

  ```swift
  .contextMenu(forSelectionType: OpenTab.ID.self) { ids in
      // Show Tab (only if ids.count == 1), Copy URL(s), Open with Velja, Select Same Website (Phase 5), Divider,
      // Save Snapshot, Hibernate…, Close Tabs…  — all operate on `ids` (right-clicked set), not the whole selection
  } primaryAction: { ids in
      // Return or double-click
      if ids.count == 1, let tab = model.openTab(id: ids.first!) { Task { await model.showTab(tab) } }
  }
  ```

  - Tab Shelf: the primary action restores `ids`.
  - Add model helpers that take an explicit ID set: `copyURLs(ids:)`, `showTab(id:)`, `restore(ids:)` and so on. Existing "selected" functions call them with the current selection.
- `copyURL` → `copyURLs([URL])` joins the URLs with `"\n"`. The status message reads "Copied 3 URLs".
- **⌘C in list:** on each `List`, `.onCopyCommand { [NSItemProvider(object: joinedURLs as NSString)] }` for the current selection. The search field keeps its own ⌘C.
- **Esc in list:** `.onExitCommand { model.clearOpenSelection() }` (archived: `clearArchivedSelection`).
- **Focus:** add `@FocusState private var listFocused: Bool` to each Content view and `.focused($listFocused)` on the List. Expose a way for the search field to request it (see 3b), e.g. a `model.listFocusRequest` counter observed with `.onChange` → `listFocused = true`.

### 3b. Search field key handling (`SearchToolbarField.swift`)

Add callbacks to `SearchToolbarField` / `SearchToolbarItem`: `onMoveDown`, `onSubmit`, `onCancel`. Implement `control(_:textView:doCommandBy:)` in the Coordinator:

```swift
func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    switch selector {
    case #selector(NSResponder.moveDown(_:)):        parent.onMoveDown(); return true
    case #selector(NSResponder.insertNewline(_:)):   parent.onSubmit();   return true
    case #selector(NSResponder.cancelOperation(_:)):
        if !textView.string.isEmpty { return false } // let NSSearchField clear itself
        parent.onCancel(); return true               // empty → hand focus to list
    default: return false
    }
}
```

Wire-up in `ActiveTabsView`:
- `onMoveDown`: if the selection is empty, select the first filtered tab; then focus the list.
- `onSubmit`: show the first filtered tab (`filteredOpenTabs.first`).
- `onCancel`: focus the list.

`ArchivedTabsView` is the same, except `onSubmit` restores the first filtered record.

### 3c. Type-to-search (optional, last step of the phase)

When the list is focused and the user types a printable character without ⌘/⌃, append it to the section's search text and focus the search field:

```swift
.onKeyPress(phases: .down) { press in
    guard press.modifiers.isDisjoint(with: [.command, .control]), let c = press.characters.first, !c.isWhitespace, c.isLetter || c.isNumber else { return .ignored }
    model.openSearchText += press.characters; focusSearch(); return .handled
}
```

**Fallback:** if this fights native type-select or loses the first character, skip 3c. Note it in the summary.

### Tests and docs

- Model tests for the ID-based helpers:
  - `copyURLs` joins with newlines.
  - The first-result helpers return `nil` for an empty filter.
- Update the README "Show an existing tab" section: double-click and Return now show the tab. Plain single-click on title or URL still does not.

**Accept:**
- Arrow keys move the selection and ⇧-arrows extend it.
- Return shows the tab (Open) or restores (Shelf).
- From search: ↓ enters the list, Return acts on the top hit, Esc clears and then focuses the list.
- Right-clicking an unselected row acts on that row only.
- Auto-refresh every 5 s does not drop the selection or keyboard focus.

---

## Phase 4 — Centralised actions, confirmations, menu commands & shortcuts

### 4a. App-owned model

- New `Sources/TabsManager/AppServices.swift`: `@MainActor final class AppServices { static let shared = AppServices(); let model = AppModel() }`.
- `RootView` takes `model` as a parameter (no `@State` creation).
- `TabsManagerApp` uses `AppServices.shared.model` and passes it to `RootView` and to the new `TabsManagerCommands(model:)`.

### 4b. Confirmations move into the model

The model owns which confirmation is pending, so toolbar buttons and menu shortcuts trigger the same dialogs:

```swift
enum PendingConfirmation: Identifiable {
    case hibernate(ids: Set<OpenTab.ID>)
    case closeTabs(ids: Set<OpenTab.ID>)
    case hibernateWindow(BrowserWindowKey, tabCount: Int)
    case deleteRecords(ids: Set<ArchivedTab.ID>)
    case openAndRemove(ids: Set<ArchivedTab.ID>)
    case openAndRemoveWindow(ArchivedWindowGroup)
    case openWithVelja(urls: [URL])          // batch frozen at request time (keeps current guarantee)
    var id: String { ... }
}
var pendingConfirmation: PendingConfirmation?
```

- Model request functions: `requestHibernateSelected()`, `requestCloseSelected()`, `requestOpenWithVeljaSelected()`, and so on. Each does nothing when the selection is empty.
- **Exactly one** `.confirmationDialog` in `RootView`, driven by `pendingConfirmation`.
  - Use `presenting:` with an `isPresented` binding derived from `pendingConfirmation != nil`.
  - Copy each dialog's existing title, button label (with counts) and message verbatim from the current views.
- Delete the `@State isConfirming…` from `ActiveTabsView`, `ArchivedTabsView`, `OpenWindowHeader` and `ArchivedWindowHeader`, and simplify `OpenSelectedWithVeljaButton` into a plain button that calls the request function.
- Confirmed actions operate on the IDs/URLs captured in the enum. They must not use the live selection, which can change during a refresh.

### 4c. Commands (`Sources/TabsManager/TabsManagerCommands.swift`, new; fold `SearchCommands` into it)

- **View menu** (`CommandGroup(before: .sidebar)`):
  - "Open Tabs" ⌘1 / "Tab Shelf" ⌘2 (sets `model.section`).
  - "Refresh" ⌘R.
- **New `CommandMenu("Tabs")`**, items enabled by section and selection:
  - Open Tabs: Show Tab (Return — label only; do not bind Return in the menu), Save Snapshot ⌘S, Hibernate… ⇧⌘H, Close Tabs… ⌘⌫, Select Background Tabs ⇧⌘B, Clear Selection.
  - Tab Shelf: Restore ⌘O, Open & Remove… ⌥⌘O, Delete Records… ⌘⌫.
  - Both: Copy URLs ⇧⌘C, Open with Velja… ⇧⌘O.
- Keep "Find ⌘F" (existing `focusSearchAction` FocusedValue).
- Disable menu items with `.disabled(...)` from model state. **Fallback:** if menu enablement does not update reliably, leave the items enabled and guard inside the action. Model functions already no-op on an empty selection.
- Add the shortcut to every toolbar tooltip, e.g. `"Save Snapshot (⌘S)"`, `"Hibernate (⇧⌘H)"`.
- `⌘⌫` must keep deleting text while the search field is being edited. Menu key equivalents are handled before the field editor, so the menu action must check first:

  ```swift
  if let editor = NSApp.keyWindow?.firstResponder as? NSTextView {
      editor.deleteToBeginningOfLine(nil)   // behave like a text field
  } else {
      model.requestCloseSelected()          // or requestDeleteRecordsSelected() on Tab Shelf
  }
  ```

  No other shortcut needs this guard. ⌘C is not bound in the menu (the list uses `onCopyCommand`), and ⇧⌘C, ⌘S, ⇧⌘H, ⇧⌘O, ⌘O and ⌥⌘O don't conflict with text editing.
- The single `confirmationDialog`'s title is computed from the pending case (e.g. `model.pendingConfirmation?.title ?? ""`). Put `title`, `confirmLabel`, `message` and `isDestructive` as computed properties on `PendingConfirmation`.

### Tests

- Model tests:
  - Each `request…` sets the right `pendingConfirmation` with frozen IDs and does nothing on an empty selection.
  - Confirming `.hibernate(ids:)` after the selection changed still acts on the captured IDs. Use a fake path: test `.deleteRecords` against a temp `ArchiveRepository`, as the existing rollback test does. Do not touch live browsers.

**Accept:**
- Every shortcut in the keyboard map for Phases 3–4 works and appears in the menu bar.
- Destructive shortcuts always show the same confirmation as the toolbar.
- Cancelling changes nothing.

---

## Phase 5 — Bulk helpers (duplicates, group by website, same-site)

1. **Select Duplicates (⌘D)**, plus a header button next to "Background Tabs":
   - Sets `selectedOpenTabIDs = DuplicateFinder.extraCopies(in: filteredOpenTabs)`.
   - Status message: "Selected N duplicate tabs (one copy of each kept)".
2. **Group by Website:**
   - `@AppStorage("openGrouping")` with `enum OpenGrouping: String { case window, website }`.
   - A segmented `Picker` in `ActiveTabsHeader`, and View menu items ⌥⌘1 / ⌥⌘2.
   - Model: new `OpenSiteGroup { host: String; tabs: [OpenTab] }` built from the **filtered** tabs (`openSiteGroups`).
     - Host as in `TabSearchIndexEntry`. Non-HTTP URLs are grouped under "Other".
     - Sorted by tab count descending, then host.
     - Recompute alongside `openWindowGroups` in the same filter pass.
   - `ActiveTabsContent` switches on grouping.
     - Website sections get a lightweight header: host, count, "Select Site" button.
     - Window-only actions (Save Window, Hibernate Window) appear only in window mode.
3. **Select Same Website:**
   - List context-menu item.
   - Adds every *filtered* open tab whose host matches any host among the right-clicked IDs.

### Tests

- `extraCopies` integration in the model.
- `openSiteGroups` grouping and order.
- Grouping respects the search filter.
- Switching grouping keeps the selection.

---

## Phase 6 — Undo (⌘Z)

Use the window's `UndoManager`, so Edit → Undo shows "Undo Hibernate 3 Tabs" and text-field undo still works.

- `RootView`: `@Environment(\.undoManager) private var undoManager`. Set `model.undoManager = undoManager` in `.onAppear` and in `.onChange(of: undoManager)`. The model property is `@ObservationIgnored weak var undoManager: UndoManager?`.
- After each **successful** action, register an inverse and call `setActionName`:

  | Action | Inverse |
  |---|---|
  | Save Snapshot / Save Window | Save the captured `previousArchiveTabs` back to the repository |
  | Hibernate / Hibernate Window | Reopen the closed tabs via `automation.restore` (temporary `ArchivedTab(openTab:)` values), then save `previousArchiveTabs` |
  | Close Tabs | Reopen the closed URLs via `automation.restore` |
  | Delete Records (shelf) | Save the captured previous archive |
  | Open & Remove | Save the captured previous archive. Do not close the opened tabs. |

- Expose these as model functions (`undoArchive(to:)`, `reopen(_ openTabs:)`) so they are testable.
- Swift 6: if `registerUndo(withTarget:handler:)` complains about isolation, wrap the body in `MainActor.assumeIsolated { Task { await ... } }`.
- Redo is out of scope; do not register redo actions.
- **Known limitation (document it in TESTING.md):** reopened tabs open in the browser's front window, not their original window or position.

### Tests

- `undoArchive(to:)` round-trips through a temp repository.
- Delete followed by undo restores the IDs.
- A failed save during undo raises an alert and keeps state consistent.

---

## Phase 7 — Fix archive record matching

Problem: `ArchivedTab.matches(_:)` (`Sources/TabsManagerCore/ArchivedTab.swift`) uses `browser + originalWindowIndex + url`. Reordering windows makes "Save Window" replace records that belong to a different window.

1. Add optional, Codable fields to `ArchivedTab`: `originalBrowserWindowID: String?` and `originalBrowserTabID: String?`, filled from `OpenTab` in `init(openTab:)`.
   - Synthesized `Codable` decodes missing optionals as `nil`, so old `archive.json` files still load.
   - Keep `ArchiveDocument.version = 1`.
2. New `matches` rule. The browser and URL must always be equal, then:
   - If both sides have a tab ID, the tab IDs are equal.
   - Else, if both have a window ID, the window IDs are equal.
   - Else (legacy), the window indexes are equal.

   Requiring URL equality guards against Chromium tab IDs being reused after a browser restart.
3. Tests in `ArchiveRepositoryTests`:
   - The existing `identifiesTheSameTabWhenResavingAWindow` still passes (legacy path).
   - Same tab ID with a different window index matches.
   - Same window index with different window IDs does **not** match.
   - Same tab ID with a different URL does not match.
   - A legacy JSON fixture without the new keys decodes.

---

## Phase 8 — Global Quick Switcher (⌥Space)

A Spotlight-style floating panel that searches open tabs (and, in a second mode, the shelf) from any app.

### 8a. Global hotkey — `Sources/TabsManager/GlobalHotKey.swift` (Carbon, no permission needed)

```swift
import Carbon.HIToolbox

@MainActor
final class GlobalHotKey {
    nonisolated(unsafe) private static var handlers: [UInt32: @MainActor () -> Void] = [:]
    nonisolated(unsafe) private static var eventHandler: EventHandlerRef?
    private var ref: EventHotKeyRef?
    private let id: UInt32

    init(id: UInt32 = 1) { self.id = id }

    /// Returns false if the combination is taken by another app.
    func register(keyCode: UInt32, carbonModifiers: UInt32, action: @escaping @MainActor () -> Void) -> Bool {
        unregister()
        Self.installHandlerIfNeeded()
        Self.handlers[id] = action
        let hotKeyID = EventHotKeyID(signature: OSType(0x5442_4D47) /* 'TBMG' */, id: id)
        return RegisterEventHotKey(keyCode, carbonModifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref) == noErr
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        Self.handlers[id] = nil
    }

    private static func installHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            Task { @MainActor in GlobalHotKey.handlers[id]?() }
            return noErr
        }, 1, &spec, nil, &eventHandler)
    }
}
```

Presets (no key recorder), stored in `@AppStorage("quickSwitcherHotKey")`:

| Preset | Key code | Modifiers |
|---|---|---|
| ⌥Space (default) | `kVK_Space` | `optionKey` |
| ⌃⌥Space | `kVK_Space` | `controlKey \| optionKey` |
| ⌥⌘T | `kVK_ANSI_T` | `optionKey \| cmdKey` |
| Off | — | — |

If `register` returns false, show "Shortcut is in use by another app" in Settings.

### 8b. Panel — `Sources/TabsManager/QuickSwitcher/QuickSwitcherController.swift`

- `final class QuickSwitcherPanel: NSPanel { override var canBecomeKey: Bool { true } }`
  - `styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView]`, `titleVisibility = .hidden`, `titlebarAppearsTransparent = true`, `isMovableByWindowBackground = true`.
  - `level = .floating`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]`, `hidesOnDeactivate = false`, `isReleasedWhenClosed = false`.
  - Size 680×420, centred horizontally at about 30% from the top of the screen that has the mouse.
  - Content: `NSHostingView(rootView: QuickSwitcherView(state: state, model: model))`.
- `@MainActor final class QuickSwitcherController`:
  - `toggle()`: if visible, hide; otherwise reset `state` (query "", mode `.open`, selection index 0), position, `makeKeyAndOrderFront`, focus the text field, and start `Task { await model.refreshTabs() }`. Cached results are shown instantly and update when the refresh lands.
  - Hide on `NSWindow.didResignKeyNotification` for the panel.
  - **Keyboard:** while visible, install `NSEvent.addLocalMonitorForEvents(matching: .keyDown)` and remove it on hide. This is more reliable than SwiftUI `onKeyPress` inside a text field. Match by `keyCode` + `modifierFlags.intersection(.deviceIndependentFlagsMask)`, and return `nil` when handled:

    | Key | keyCode | Open mode | Shelf mode |
    |---|---|---|---|
    | Esc | 53 | Hide | Hide |
    | ↑ / ↓ | 126 / 125 | Move selection (clamped) | same |
    | Tab | 48 | Switch to Shelf mode | Switch to Open mode |
    | Return | 36 | Hide, then `model.showTab` | `model.restore(ids:)`, hide |
    | ⌘Return | 36 + cmd | Save Snapshot of that tab (stay open, flash "Saved") | Open & Remove that record (no confirm — single record, removed only on successful open), hide |
    | ⌥Return | 36 + opt | Hibernate that tab (saves first; no confirm for a single tab), stay open | — |
    | ⇧⌘C | 8 + shift+cmd | Copy URL, flash "Copied" | same |

- Retain the selected item by **ID**, not index, so a background refresh doesn't jump the highlight. Fall back to index 0 if the ID disappears.

### 8c. View — `QuickSwitcherView.swift` + `QuickSwitcherState` (`@Observable`)

- `QuickSwitcherState`: `query`, `mode` (`.open` / `.shelf`), `selectedID: UUID?`, `flash: String?`.
- Results:
  - `TabSearch.rank(model.openTabs or model.archivedTabs, entries: model.openSearchIndex/archivedSearchIndex, query: TabSearchQuery(state.query), duplicateURLs: ...)`, first 50.
  - Expose the indexes and duplicate sets from `AppModel` as read-only.
  - An empty query shows active tabs first, then the rest in window order (Open), or most recent first (Shelf).
- Layout:
  - Large `TextField` (`.plain`, title2 font, `@FocusState` focused `onAppear`), with the placeholder "Search open tabs…" or "Search shelf…" and a mode chip on the right ("Open ⇥ Shelf").
  - Divider.
  - `ScrollViewReader` + `LazyVStack` of rows: browser name (callout, secondary), title (1 line), host (secondary). Highlight the selected row with an accent-coloured rounded background and `scrollTo(selectedID)` on change. A mouse click selects; a double-click triggers Return.
  - Footer hint bar: "↩ Show  ⌘↩ Save  ⌥↩ Hibernate  ⇧⌘C Copy  ⇥ Shelf  esc Close" (shelf variant: "↩ Restore  ⌘↩ Open & Remove …").
  - Background `.regularMaterial`, corner radius 14.
- Errors from `showTab` already set `model.alert`. Because the panel hides first, bring the main window forward so the alert is visible: `NSApp.activate()` and order the main window front.

### 8d. App wiring

- `@NSApplicationDelegateAdaptor(AppDelegate.self)`. In `applicationDidFinishLaunching`, create `QuickSwitcherController(model: AppServices.shared.model)` and register the hotkey from the stored preset. Re-register when the preset changes (observe `UserDefaults.didChangeNotification` or have Settings call `AppDelegate`).
- `Settings { SettingsView() }` scene:
  - Quick Switcher shortcut picker plus an in-use warning.
  - "Launch at login" toggle using `SMAppService.mainApp.register()/unregister()`. Show the error text on failure; ad-hoc signed builds may refuse.
  - "Auto-refresh interval" (3 / 5 / 10 s) read by `ActiveTabsView.autoRefresh`.
- `MenuBarExtra("TabsManager", systemImage: "rectangle.stack")` with: "Quick Switcher" (shows the shortcut), "Open TabsManager Window", "Refresh Tabs", Divider, "Quit".
  - Gate it with `@AppStorage("showMenuBarIcon") = true` and a Settings toggle.
- Keep the app running when the last window closes. SwiftUI's default on macOS is not to terminate; verify, and if needed implement `applicationShouldTerminateAfterLastWindowClosed` → `false`.
- "Open TabsManager Window": `NSApp.activate()` and reopen the window through `@Environment(\.openWindow)`. Give the `WindowGroup` an `id: "main"`; if the window already exists, bring it to the front.

### Tests

- `QuickSwitcherState` / result-building logic is a pure function (`QuickSwitcherResults.build(...)`). Test:
  - Mode switching.
  - Ranking passthrough.
  - The 50-item cap.
  - The empty-query ordering.
  - Selection retained by ID across a data refresh, falling back to the first item.
- Hotkey preset ↔ (keyCode, modifiers) mapping table.

**Accept (manual):**
- With TabsManager's window closed and another app in front, ⌥Space opens the panel over a full-screen app on any Desktop.
- Typing filters instantly; ↓↑ move; Return jumps to the tab and the panel disappears.
- Tab switches to the shelf; Return restores.
- Esc closes; clicking elsewhere closes.
- The shortcut can be changed or turned off in Settings.

---

## Phase 9 — Docs, version, final pass

- `README.md`: new sections "Keyboard shortcuts" (the table above), "Search syntax", "Quick Switcher", "Undo".
- `Packaging/TESTING.md`: a manual checklist for every phase's acceptance criteria.
- `Packaging/Info.plist`: `CFBundleShortVersionString` = `0.4.0`.
- Run `swift test`, then `Packaging/install.sh`, then do a manual smoke test of the keyboard map end to end.

---

## Status and deviations (2026-11-25)

All phases are done; 0.4.0 is build 32. Where the result differs from this plan:

- **Firefox and Zen** (build 35) go through the TabsManager Bridge extension, a native messaging helper in the app bundle and a Unix socket (`ExtensionBridge`); see the README. Since build 45 the Chromium browsers use the same extension (loaded unpacked) and AppleScript is used for Safari only.
- **Renamed** from TabShelf to TabsManager in build 33 (bundle ID `com.codex.tabshelf` → `com.tabsmanager.app`). This plan was rewritten with the new names, so older text such as the baseline above now shows them too. On first launch `LegacyMigration` moves `Application Support/TabShelf` and copies the old settings.

- **Undo (Phase 6)** reverts by diff (the records an action added or removed), not by restoring a copy of the whole archive. A whole-archive restore would erase saves made after the action.
- **Close safety** was not in the plan. Every close (Hibernate, Close Tabs, Hibernate Window, ⌥Return in the switcher) reads the tabs again first and closes nothing if a tab moved or disappeared, because closing is by window and tab position. This costs one extra scan (about 0.4–1.7 s) per close.
- **Hibernate Window confirmation** stores tab IDs, not the window position, so reordering windows while the dialog is open cannot hit another window.
- **Archive safety**: a save is refused while the archive has not loaded or failed to load, so it can never overwrite the file with an empty list.
- **Large undo** of Hibernate or Close Tabs (more than 10 tabs) asks before reopening; Cancel puts the step back on the undo stack.
- **Shortcut recorder** in Settings replaces the three presets (build 32).
- **Closes read only the affected browsers** before and after closing (build 32).
- **AppModel** is split into extensions by topic (+Browsers, +Selection, +Archive, +Undo, +Confirmations).
- **Dialog buttons** use the default style instead of the destructive role (red on red was hard to read). Return now confirms them.
- **Test seam**: `BrowserAutomating` protocol with a fake, so model tests exercise save, close and undo without a browser.
- Selection survives auto-refresh because the model keeps IDs that are still present; keyboard focus is not restored explicitly.
- Not checked by hand: the ⌥Space hotkey (it may clash with another app's shortcut; Settings offers ⌃⌥Space and ⌥⌘T) and the menu bar icon.

---

## Out of scope (possible later work)

- YouTube queue capture.
- Tags or notes on shelf records; export of the shelf to Markdown.
- A custom shortcut recorder (presets are enough for now).
- Reopening restored tabs into their original window and position.
