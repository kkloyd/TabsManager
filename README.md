# TabShelf

TabShelf is a local-first macOS tab shelf. It reads tabs from running AppleScript-capable browsers, saves selected tabs locally, and restores individual records to their original browser.

## Hibernate

The **Hibernate** action saves selected tabs locally, then closes them to release browser memory. **Save Snapshot** saves the same records without closing browser tabs.

Saving a tab again updates its existing record. A record is matched by browser, URL and the browser's own tab ID (window ID for Safari), so reordering windows never overwrites another window's record. Browsers hand out new IDs after a restart or when a page is reopened, so saving it again then adds a second record rather than replacing the first; search `is:dup` on Tab Shelf to find these. Records saved before version 28 are still matched by window number until they are saved again.

## Supported in this MVP

- Read tabs: Safari, Google Chrome, Chromium, Helium, Microsoft Edge, Brave, Vivaldi, and Opera.
- Restore saved URLs: all listed browsers plus Firefox.
- Firefox tab reading: requires the planned browser bridge because Firefox does not expose an AppleScript tab dictionary.
- YouTube: saves video, playlist, and timestamp information already present in the URL. Reading an ad-hoc queue requires the planned browser bridge.
- Browser windows are shown as groups. A whole window can be selected or saved with one action.
- Open tabs refresh automatically (every 5 seconds by default; 3 or 10 in Settings) while the TabShelf window is focused and the Open Tabs screen is visible.
- Hibernating every tab in a window closes the browser window itself.

macOS asks for Automation permission the first time TabShelf reads a browser. Denying it leaves the browser untouched and shows a warning in the app.

## Copy links and choose another browser

Both Open Tabs and Tab Shelf have row buttons and right-click actions for **Copy URL** and **Open with Velja**. Copy preserves the complete URL. Opening one row goes directly to Velja's browser picker; the toolbar action asks for confirmation before sending the selected batch.

This uses [Velja's documented URL scheme](https://sindresorhus.com/velja#scripting), including repeated `url` parameters and the `prompt` flag. Velja must already be installed; no default-browser changes or browser extensions are needed. Only HTTP/HTTPS links are sent. Original tabs, selections, and saved records are kept even if the picker is cancelled.

## Show an existing tab

In **Open Tabs**, use the row's **Show Tab** button to select that existing tab in its browser and bring its window forward, switching to the Desktop containing that window. Right-click **Show Tab** does the same. The title and URL are not clickable, so reading or selecting them cannot switch apps. This does not open a duplicate, change selections, or modify the archive; the checkbox still selects tabs for bulk actions.

Search is centered in the main toolbar on both screens and receives focus with **Command-F**. Its width stays fixed when focused or typing and compresses only when window space is limited. Open-window headers provide separate **Save Window** and red **Hibernate Window** actions. Hibernating a window confirms the full tab count, saves every tab—including tabs hidden by search—and closes the browser window.

Chromium-based browsers use stable tab IDs, so tab/window reordering and moving a tab between windows are supported. Safari exposes only a window ID and tab positions: TabShelf matches a unique URL within the original window and reports an error if the URL is ambiguous or no longer there. Refresh after moving a Safari tab to another window or navigating it. Firefox still requires the planned tab bridge.

## Keyboard

- **↑ ↓**, **⇧↑ ⇧↓**, **⌘A** move, extend and select in either list; **Esc** clears the selection; **⌘C** copies the selected URLs.
- **Return** or double-click shows the selected tab (Open Tabs, exactly one selected) or restores the selected records (Tab Shelf).
- In search: **↓** moves into the list (selecting the first result if nothing is selected), **Return** shows or restores the top result, **Esc** clears the query, and **Esc** on an empty query moves to the list.
- Right-click acts on the clicked row, or on the whole selection if the row is part of it.
- Headers show "X of Y shown" while a search is active.

## Quick Switcher

Press **⌥Space** in any app to search your open tabs in a floating panel. It shows the last scan at once and rescans in the background. **Tab** switches between open tabs and the shelf. Up to 50 results are listed.

| Key | Open tabs | Shelf |
| --- | --- | --- |
| ↑ ↓ | Move | Move |
| Return or double-click | Show the tab | Restore |
| ⌘Return | Save Snapshot | Open & Remove |
| ⌥Return | Hibernate that tab (no confirmation) | — |
| ⇧⌘C | Copy URL | Copy URL |
| Esc or click elsewhere | Close | Close |

Hibernating from the panel rescans first and does nothing if the tab can no longer be identified. The app keeps running after its window is closed; use the menu bar icon, the Dock icon or the hotkey, and ⌘Q to quit. **Settings** (⌘,) changes or turns off the shortcut, hides the menu bar icon, enables launch at login and sets the refresh interval. Undo for panel actions is available only while the main window is open.

## Undo

**Edit → Undo** (⌘Z) reverses Save, Hibernate, Close Tabs, Delete Records and Open & Remove, newest first. Undoing a Hibernate reopens the tabs and removes the records only if every tab reopened. Undoing Open & Remove brings the records back but leaves the opened tabs. Reopened tabs open in the browser's front window, not their original window or position. Undo history lasts until the app quits, there is no Redo, and a partly failed action cannot be undone. While typing in the search field, ⌘Z undoes text.

## Duplicates and websites

**Duplicates** (⌘D) selects every extra copy of a URL open more than once among the tabs currently shown, keeping one of each (the active tab if there is one, otherwise the first). Review the selection, then Close Tabs. **Group by Website** lists tabs under their site (`www.` ignored; non-web URLs under "Other"), biggest sites first, with a **Select Site** button; the choice is remembered. Right-click → **Select Same Website** adds all shown tabs on the same site(s) as the clicked tabs. Window-level actions (Save Window, Hibernate Window) exist only in window grouping.

## Menu shortcuts

Every action is in the menu bar (View and Tabs menus). Destructive actions and Velja batches always ask first, from the toolbar, a shortcut or the right-click menu alike.

| Key | Open Tabs | Tab Shelf |
| --- | --- | --- |
| ⌘1 / ⌘2 | Open Tabs / Tab Shelf | same |
| ⌘R | Refresh | — |
| ⌘S | Save Snapshot | — |
| ⇧⌘H | Hibernate… | — |
| ⌘⌫ | Close Tabs… | Delete Records… |
| ⌘O | — | Restore |
| ⌥⌘O | — | Open & Remove… |
| ⌘D | Select Duplicates | — |
| ⌥⌘1 / ⌥⌘2 | Group by Window / Website | — |
| ⇧⌘B | Select Background Tabs | — |
| ⇧⌘C | Copy URLs | Copy URLs |
| ⇧⌘O | Open with Velja… | Open with Velja… |
| ⌘Z | Undo | Undo |

⌘⌫ keeps deleting text while the search field is being edited.

## Search syntax

Each screen keeps its own query. Words are matched separately in any order (`github pull`), ignoring case and accents. Use `"quoted phrase"` for an exact phrase and `-word` to exclude. Filters: `b:chrome` (browser, prefix match), `d:github.com` (site), `w:2` (window), `is:active`, `is:dup` (URL open more than once), `is:yt` (YouTube). Repeating a filter key matches either value (`w:1 w:2`); different filters must all match.

## Develop

```sh
swift test
swift run TabShelf
```

Show Tab requires TabShelf to be enabled in System Settings → Privacy & Security → Accessibility. Quit and reopen TabShelf after enabling it. The shared window activator combines native window IDs, live window and tab titles, and bounds across Desktops; Screen Recording is not required. Accessibility labels can add the browser and profile to the live tab title; TabShelf recognizes those labels even when the browser window has a custom name. If two windows still have matching titles and bounds, TabShelf reports an ambiguity instead of choosing an arbitrary window.

Every Show Tab attempt replaces `~/Library/Application Support/TabShelf/Logs/show-tab.json` with a local diagnostic report: permissions, window bounds, title lengths, matching results, activation return codes, and Desktop/focus verification. URLs, title text, and AppleScript output are excluded. Errors include an **Open Log** button; missing Accessibility permission also offers **Open Settings**.

Local ad-hoc builds change signing identity after rebuilding. If Accessibility is enabled but the diagnostic says it is denied, quit TabShelf, remove its old Accessibility entry, add `/Applications/TabShelf.app`, enable it, and reopen. Sign distributed updates with the same certificate to preserve their designated signing requirement.
