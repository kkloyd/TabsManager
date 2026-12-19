<img src="Packaging/AppIcon-preview.png" width="96" alt="TabsManager icon">

# TabsManager

TabsManager is a local-first macOS tab manager. It reads tabs from running browsers, saves selected tabs locally, and restores individual records to their original browser. Everything can be done from the keyboard, and a global Quick Switcher finds any open tab from any app.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/open-tabs-dark.png">
  <img src="docs/screenshots/open-tabs-light.png" alt="Open Tabs: tabs of running browsers grouped by window">
</picture>

**Saved** keeps tabs on this Mac until you need them again:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/saved-dark.png">
  <img src="docs/screenshots/saved-light.png" alt="Saved: saved tabs grouped by their original window">
</picture>

**Quick Switcher** finds an open or saved tab from any app:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/quick-switcher-dark.png">
  <img src="docs/screenshots/quick-switcher-light.png" alt="Quick Switcher: searching open tabs">
</picture>

## Supported browsers

- Safari: through AppleScript.
- Google Chrome, Chromium (including ungoogled-chromium), Helium, Microsoft Edge, Brave, Vivaldi, Opera, Firefox and Zen: through the TabsManager Bridge extension (see below).
- YouTube: video, playlist and timestamp information already in the URL is saved.

## Browser extension

Every browser but Safari connects through a small extension:

```
extension (tabs API) ⇄ native messaging ⇄ TabsManagerBridge helper ⇄ Unix socket ⇄ app
```

- The extension sends the whole tab list whenever a tab opens, closes, moves or changes, so tabs update at once, even with the TabsManager window in the background.
- Show, close and reopen go by the browser's tab ID, so a moved tab is still the right tab.
- Show Tab selects the tab, focuses its window and brings the browser forward.
- Restore opens the URLs in the browser's front window. Pages a browser does not let extensions open (`about:config`, `chrome://`, `file:` and similar) are reported. If the browser is not running, TabsManager asks, launches it in the background and waits up to 20 seconds for the extension; if it never connects, Restore reports that the extension is not installed. A running browser whose extension is not connected yet gets 12 seconds to reconnect. There is no fallback that opens URLs without the extension.
- If the browser is running and the extension is not connected, Open Tabs shows a warning. **Settings → Browser Extension** shows each installed browser as Connected, Running (extension not connected) or Not running.

One script (`BrowserExtension/src/background.js`) serves both families. `Packaging/build-extensions.sh` assembles `.build/extensions/firefox` (Manifest V2, ID `bridge@tabsmanager.app`) and `.build/extensions/chromium` (Manifest V3; the `key` in `manifest.chromium.json` fixes its ID to `fadaekadhdnpeogiaaflecpdcckflben`, which the native messaging manifest allows).

**Setup.**

1. Install the app with `Packaging/install.sh`. On launch it writes `com.tabsmanager.bridge.json` into each browser's `NativeMessagingHosts` folder under `~/Library/Application Support` (Mozilla and zen always; a Chromium browser's folder only once that browser has run) and copies the Chromium extension to `~/Library/Application Support/TabsManager/Browser Extension`.
2. In **Settings → Browser Extension**, click **Install Extension…** next to each browser:
   - **Firefox, Zen:** the signed `.xpi` opens in the browser; confirm **Add**. Firefox and Zen only keep extensions that Mozilla signed. Sign once as *unlisted* (free, not published in the add-on store): create API credentials at <https://addons.mozilla.org/developers/addon/api/key/>, then run `AMO_JWT_ISSUER=… AMO_JWT_SECRET=… Packaging/sign-extension.sh`, and run `install.sh` again to bundle the newest `.xpi` from `BrowserExtension/dist`. Raise the version in `manifest.firefox.json` before signing a changed extension.
   - **Chromium browsers:** the folder path is copied and the browser's Extensions page opens. Turn on **Developer mode**, click **Load unpacked**, press ⌘⇧G, paste the path, press Return and click **Select**. The browser reloads the folder when it starts, so later app updates reach the extension. Some browsers show a reminder about developer-mode extensions.
   - A browser that was not running when the app launched gets its native messaging manifest on the next launch of TabsManager after the browser first ran.

`~/Library/Application Support/TabsManager/Logs/bridge.log` lists connections, disconnections and tab counts (no URLs or titles), and is started fresh at each launch.

Checked with Firefox 160 and Zen 1.24 (Gecko 160): listing, live updates, show, close, open and error replies. Show Tab across Desktops was checked in Firefox. The Chromium build was checked in Google Chrome: Show Tab in another window, including a tab Memory Saver had discarded. Restore was checked in Safari. Not yet checked: the other Chromium browsers, and Zen workspaces (tabs of other workspaces are listed; showing one may not switch workspace).

Records saved from Chromium browsers before build 45 were matched by AppleScript tab IDs, which may differ from the extension's: if saving such a tab again adds a second record (`is:dup` finds them).

macOS asks for Automation permission the first time TabsManager reads Safari. Denying it leaves Safari untouched and shows a warning in the app.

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

Extension browsers use stable tab IDs, so reordering tabs or windows and moving a tab between windows are supported. Safari exposes only a window ID and tab positions: TabsManager matches a unique URL within the original window and reports an error if the URL is ambiguous or gone. Refresh after moving a Safari tab to another window.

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
