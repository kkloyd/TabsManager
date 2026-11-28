# TabsManager

TabsManager is a local-first macOS tab manager. It reads tabs from running browsers, saves selected tabs locally, and restores individual records to their original browser. Everything can be done from the keyboard, and a global Quick Switcher finds any open tab from any app.

## Supported browsers

- Through AppleScript: Safari, Google Chrome, Chromium, Helium, Microsoft Edge, Brave, Vivaldi and Opera.
- Through the TabsManager Bridge extension: Firefox and Zen (see below). They support the same actions as the others.
- YouTube: video, playlist and timestamp information already in the URL is saved.

## Firefox and Zen

Firefox and Zen have no AppleScript for tabs, so they connect through a small extension:

```
extension (tabs API) ⇄ native messaging ⇄ TabsManagerBridge helper ⇄ Unix socket ⇄ app
```

- The extension sends the whole tab list whenever a tab opens, closes, moves or changes, so their tabs update at once, even with the TabsManager window in the background.
- Show, close and reopen go by the browser's tab ID, so a moved tab is still the right tab.
- Show Tab selects the tab, focuses its window and brings the browser forward.
- Restore opens the URLs in the browser's front window. Pages a browser does not let extensions open (`about:config`, `file:` and similar) are reported. Without the extension connected, Restore falls back to `open`.
- If the browser is running and the extension is not connected, Open Tabs shows a warning. Settings → Firefox and Zen shows which are connected.

**Setup.**

1. Install the app with `Packaging/install.sh`. On launch it writes `com.tabsmanager.bridge.json` into `~/Library/Application Support/Mozilla/NativeMessagingHosts/` (read by both Firefox and Zen) and, in case a later Zen moves it, `~/Library/Application Support/zen/NativeMessagingHosts/`. It points at `TabsManager.app/Contents/Helpers/TabsManagerBridge`.
2. Install the extension in each browser:
   - **To try it:** open `about:debugging#/runtime/this-firefox`, click **Load Temporary Add-on…** and choose `manifest.json` (Settings → **Show Extension Folder** reveals it). A temporary add-on is removed when the browser quits.
   - **To keep it:** Firefox and Zen only keep extensions that Mozilla signed. Sign it once as *unlisted* (free, not published in the add-on store): create API credentials at <https://addons.mozilla.org/developers/addon/api/key/>, then run `AMO_JWT_ISSUER=… AMO_JWT_SECRET=… Packaging/sign-extension.sh`. Drag the `.xpi` from `BrowserExtension/dist` onto Firefox and Zen. Mozilla may review the extension first, which can take a while. Raise the version in `manifest.json` before signing a changed extension.

`~/Library/Application Support/TabsManager/Logs/bridge.log` lists connections, disconnections and tab counts (no URLs or titles), and is started fresh at each launch.

Checked with Firefox 160 and Zen 1.24 (Gecko 160), as a temporary add-on: listing, live updates, show, close, open and error replies. Show Tab across Desktops was checked in Firefox. Not yet checked: Zen workspaces (tabs of other workspaces are listed; showing one may not switch workspace).

macOS asks for Automation permission the first time TabsManager reads a browser. Denying it leaves the browser untouched and shows a warning in the app.

## Open Tabs and Saved

**Open Tabs** lists the tabs of running browsers, grouped by window or by website. It refreshes every 5 seconds (3 or 10 in Settings) while the TabsManager window is focused and the screen is visible. Selection is kept for tabs that are still open.

- **Save Snapshot** saves the selected tabs and leaves them open.
- **Hibernate** saves them, then closes them to free browser memory. Hibernating every tab in a window closes the window.
- **Close Tabs** closes them without saving.
- A window header offers **Save Window**, **Hibernate Window** and **Close Window** (closes without saving). Hibernate Window and Close Window always cover every tab in that window, including tabs hidden by search, and ask first.

Before closing anything, TabsManager reads the tabs of the affected browsers again. If any tab to be closed has moved or gone since the list was shown, nothing is saved or closed and an alert explains why.

**Saved** lists saved records by original window. A window header offers **Open & Remove Window** and **Delete Window** (deletes that window's shown records after asking). If that browser is not running, TabsManager asks before launching it, since a browser may also reopen its whole previous session. **Restore** reopens them in their original browser and keeps the records; **Open & Remove** reopens them and deletes the records; **Delete Records** only deletes.

### How records are matched

Saving a tab again updates its existing record. A record matches when the browser and URL agree and then the browser's own tab ID (window ID for Safari) matches, so reordering windows never overwrites another window's record. Browsers hand out new IDs after a restart or when a page is reopened, so saving it then adds a second record; search `is:dup` on Saved to find these. Records saved before build 28 are matched by window number until they are saved again.

### Show an existing tab

**Show Tab** (row button, right-click, Return or double-click) selects the tab in its browser and brings its window forward, switching to its Desktop. It opens no duplicate and changes no record.

Chromium-based browsers use stable tab IDs, so reordering tabs or windows and moving a tab between windows are supported. Safari exposes only a window ID and tab positions: TabsManager matches a unique URL within the original window and reports an error if the URL is ambiguous or gone. Refresh after moving a Safari tab to another window.

### Duplicates and websites

**Select Duplicates** (⌘D) selects every extra copy of a URL open more than once among the tabs shown, keeping one of each (the active tab if there is one, otherwise the first). Review the selection, then Close Tabs.

**Group by Website** (⌥⌘2) lists tabs under their site (`www.` ignored; non-web URLs under "Other"), biggest sites first, each with **Select Site**. The choice is remembered. Right-click → **Select Same Website** adds all shown tabs on the same sites as the clicked tabs. Save Window and Hibernate Window exist only when grouped by window.

### Copy links and Velja

**Copy URL** copies complete URLs, one per line. **Open with Velja** passes HTTP/HTTPS links to [Velja's browser picker](https://sindresorhus.com/velja#scripting). A row button or right-click sends them directly; the toolbar button and ⇧⌘O confirm the batch first. Velja must already be installed. Tabs and records are kept even if the picker is cancelled.

## Keyboard shortcuts

### In either list

| Key | Action |
| --- | --- |
| ↑ ↓, ⇧↑ ⇧↓, ⌘A | Move, extend, select all |
| Return or double-click | Show the tab (Open Tabs, one selected) / Restore (Saved) |
| Esc | Clear the selection |
| ⌘C | Copy selected URLs |
| Right-click | Acts on the clicked row, or on the whole selection if the row is part of it |

### In the search field

| Key | Action |
| --- | --- |
| ⌘F | Focus search |
| ↓ | Move into the list, selecting the first result if nothing is selected |
| Return | Show (Open Tabs) or restore (Saved) the top result |
| Esc | Clear the query; on an empty query, move to the list |

Headers show "X of Y shown" while a search is active. While typing in the field, ⌘Z and ⌘⌫ edit text.

### Menu commands

Every action is in the View and Tabs menus. Hibernate, Close Tabs, Open & Remove and Delete Records confirm first, whether started from the toolbar, a shortcut or the right-click menu; Open with Velja confirms from the toolbar and ⇧⌘O. Confirm with Return; Esc cancels.

| Key | Open Tabs | Saved |
| --- | --- | --- |
| ⌘1 / ⌘2 | Show Open Tabs / Saved | same |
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
| ⌘, | Settings | Settings |

## Search syntax

Each screen keeps its own query. Words match separately and in any order (`github pull`), ignoring case and accents.

| Syntax | Meaning |
| --- | --- |
| `"quoted phrase"` | Exact phrase |
| `-word` | Exclude results containing the word |
| `a b \| c` | Alternatives: tabs matching `a b`, or `c`. Filters and exclusions apply to all |
| `b:chrome` or `browser:` | Browser, prefix match |
| `d:github.com` or `site:` | Website |
| `w:2` or `window:` | Window number |
| `is:active` | The active tab of its window |
| `is:dup` | URL open (or saved) more than once |
| `is:yt` | YouTube |

Repeating a filter matches either value (`w:1 w:2`); different filters must all match. Results are ranked best-first: a title that starts with the word, then a word in the title, then the site, then anywhere in the URL; ties go to active tabs.

## Quick Switcher

Press **⌥Space** in any app to search open tabs in a floating panel. It shows the last scan at once and rescans in the background. **Tab** switches between open and saved tabs. Up to 50 results are listed.

| Key | Open tabs | Saved |
| --- | --- | --- |
| ↑ ↓ | Move | Move |
| Return or double-click | Show the tab | Restore |
| ⌘Return | Save Snapshot | Open & Remove |
| ⌥Return | Hibernate that tab (no confirmation) | — |
| ⇧⌘C | Copy URL | Copy URL |
| Esc or click elsewhere | Close | Close |

The app keeps running after its window is closed; reopen it from the menu bar icon (**Open TabsManager Window**) or the Dock, and quit with ⌘Q. **Settings** records any other hotkey (click the shortcut, press the new keys; it needs ⌘, ⌥ or ⌃) or turns it off, hides the menu bar icon, enables launch at login and sets the refresh interval. If another app already uses ⌥Space (some code editors do), record another one. Avoid ⌃Space and ⌃⌥Space: macOS uses them to switch input sources.

## Undo

**Edit → Undo** (⌘Z) reverses Save, Hibernate, Close Tabs, Delete Records and Open & Remove, newest first.

- Undoing Hibernate or Close Tabs reopens the tabs in the browser's front window, not their original position. Undoing Hibernate removes the new records only if every tab reopened.
- If that would reopen more than 10 tabs, TabsManager asks first. Cancel opens nothing and keeps the step, so ⌘Z offers it again.
- Undoing Open & Remove brings the records back and leaves the opened tabs.
- Undo changes only the records that action added or removed, so later saves are kept.
- History lasts until the app quits. There is no Redo, and an action that partly failed cannot be undone.
- Quick Switcher actions can be undone only while the main window is open.

## Develop

```sh
swift test
swift run TabsManager
```

Build, sign and install into `/Applications`:

```sh
Packaging/install.sh
```

The script signs ad hoc unless `SIGN_IDENTITY` names a certificate. Ad hoc builds look like a new app to macOS after every rebuild, so Accessibility and Automation must be granted again. To avoid that, run once:

```sh
Packaging/make-signing-cert.sh
```

It creates a self-signed code signing certificate, "TabsManager Dev", in the login keychain (no password needed; it is only used on this Mac). `install.sh` then signs with it automatically. Grant Accessibility one last time after the first install signed with it. Manual checks are in [Packaging/TESTING.md](Packaging/TESTING.md).

The app icon is drawn in `Packaging/AppIcon.svg`. After editing it, run `swift Packaging/make-icon.swift` to rebuild `AppIcon.icns` and the preview PNG.

The app was called TabShelf up to build 32. The script quits and deletes `/Applications/TabShelf.app`. On first launch TabsManager moves `~/Library/Application Support/TabShelf` to `TabsManager` (only if the new folder does not exist) and copies the old settings. Grant Accessibility and Automation again, and turn on launch at login again in Settings.

Show Tab requires TabsManager to be enabled in System Settings → Privacy & Security → Accessibility. Quit and reopen TabsManager after enabling it. The window activator combines native window IDs, live window and tab titles, and bounds across Desktops; Screen Recording is not required. If two windows still have matching titles and bounds, TabsManager reports an ambiguity instead of choosing one.

Every Show Tab attempt replaces `~/Library/Application Support/TabsManager/Logs/show-tab.json` with a local diagnostic report: permissions, window bounds, title lengths, matching results, activation return codes and Desktop/focus verification. URLs, title text and AppleScript output are excluded. Errors include an **Open Log** button; missing Accessibility permission also offers **Open Settings**.

Ad hoc builds change signing identity on every rebuild (see `make-signing-cert.sh` above). If Accessibility is enabled but the diagnostic says it is denied, quit TabsManager, remove its old Accessibility entry, add `/Applications/TabsManager.app`, enable it and reopen. Sign distributed updates with the same certificate to keep their designated requirement.
