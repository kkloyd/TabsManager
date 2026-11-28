# Testing TabsManager 0.4.0

1. Keep a few tabs open in one or more supported browsers.
2. Open TabsManager and approve macOS Automation access when asked.
3. Select several entries under **Open Tabs** and click **Save Snapshot**.
   You can also click **Save Window** in a window section.
   Saving the same window again updates matching records instead of creating duplicates.
   Reorder two windows that hold the same URL and save one: the other window's record must remain.
   After a browser restart, saving again is expected to add a second record.
4. Confirm that every original browser tab remains open after **Save Snapshot**.
5. Select a disposable test tab, click **Hibernate**, and confirm the prompt.
6. Confirm that the tab appears on **Saved** before it closes in the browser.
   The other open tabs must remain visible in TabsManager after hibernation.
7. Open **Saved**, select one saved record, and click **Restore**.
   Use **Select All** or a section's **Select Window** action for bulk selection.
8. Use **Open & Remove** on a disposable record and confirm it opens before disappearing from Saved.
   **Open & Remove Window** applies the same behavior to an entire archived window group.
9. Hover over action buttons and confirm each displays a short tooltip.
10. Confirm background rows have one selection circle; only the active tab shows a separate green dot.
11. Leave **Open Tabs** visible and focused, add or close a browser tab, and confirm the list refreshes within five seconds without clearing selections for unchanged tabs. Switch to another app and confirm TabsManager pauses automatic refresh until its window is focused again.
12. Select every tab in a disposable browser window, hibernate them, and confirm the browser window closes instead of leaving an empty or replacement tab.
13. In both **Open Tabs** and **Saved**, click a row's **Copy URL** icon or right-click it and choose **Copy URL**. Paste into a text editor and confirm the full URL (including query parameters and fragment) is copied. Selection must not change.
14. Click a row's globe icon or choose **Open with Velja** from its context menu. Velja's browser picker should appear immediately, with no TabsManager confirmation. Cancel the picker and verify the original tab/archive record remains.
15. Select two web tabs and click the toolbar's **Open with Velja**. Cancel the TabsManager confirmation: nothing should be sent. Repeat and confirm: both URLs should be passed to Velja as one batch. Choose a browser there to open them. Saved records and original tabs must remain.
16. Leave the bulk confirmation open during refresh: its URL count and confirmed batch must not change. A toolbar action with one selected tab still requires confirmation; a row action never does.
17. Include a browser-internal URL such as `chrome://newtab` in a batch. An explanatory error should appear and no part of the batch should be opened. Copying such URLs should still work.
18. In **Open Tabs**, click a row's **Show Tab** button or right-click and choose **Show Tab**. The existing tab and its browser window should come forward without opening a duplicate. A single click only selects the row; Return or double-click shows the tab. The selection checkbox, Copy URL, and Velja buttons must still perform only their own action.
19. Reorder browser windows and tabs before clicking a row. Extension browsers should locate the tab by its browser ID, including after moving it to another window. Minimized target windows should be restored. Close a target tab or quit its browser before clicking: an error should appear, not a replacement tab.
20. In Safari, use a unique URL within a window: reordering tabs should still show the correct tab. Identical URLs in the same Safari window must report ambiguity instead of guessing; moved, navigated, or closed tabs require a refresh.
21. In both app sections, confirm the search field is centered in the main toolbar after the window title. Press **Command-F** and confirm the visible search field receives keyboard focus; type and clear a query.
22. Confirm the top **Hibernate** button uses a red prominent style. Every open-window header must show a red **Hibernate Window** action after **Save Window**. Cancel its confirmation and verify nothing closes. In a disposable window, confirm it reports the full window tab count even while search hides some tabs, then saves all tabs and closes that window.
23. At the normal window size, confirm the centered search field stays wide. Focus it by clicking or pressing **Command-F**, type a query, and remove focus: its width must remain unchanged with no animation. Resize the window close to its minimum and confirm search compresses without hiding the other toolbar actions. Repeat on both screens.

**Hibernate** closes selected tabs after saving. **Save Snapshot** never closes tabs.

## Close safety checks

- Select a disposable tab, then move it to another position or close it in the browser before confirming Hibernate or Close Tabs. The alert "Nothing was closed" must appear, no record is added, and no other tab closes.
- Open Hibernate Window's confirmation, then reorder browser windows and confirm: only the window that was asked about closes.

## Keyboard checks

- Arrow keys move the row highlight; ⇧-arrows extend it; ⌘A selects all shown rows; Esc clears.
- Return shows the single selected tab (Open Tabs) / restores the selection (Saved); double-click does the same.
- Search: type, press ↓ (list gets focus, first result selected), Return on the search field acts on the top hit, Esc clears text, Esc again focuses the list.
- Right-click an unselected row: only that row is affected. Right-click inside a multi-selection: all selected are affected. Hibernate…/Close Tabs…/Open & Remove…/Delete Records… ask for confirmation.
- ⌘C in the list puts the selected URLs on the clipboard, one per line.
- The 5-second auto-refresh must not drop the selection or the list's keyboard focus.
- With a search active, headers read "N selected · X of Y shown".

## Quick Switcher checks (use disposable tabs)

- Close TabsManager's window, bring another app forward, press ⌥Space: the panel appears over it, on any Desktop and over a full-screen app, with the search field focused.
- Type to filter; ↑↓ move; Tab switches to Saved and back; Esc or clicking elsewhere closes.
- Return jumps to that tab and the panel disappears. In Saved, Return restores.
- ⌘Return saves (flash "Saved"); ⌥Return hibernates exactly the highlighted tab, even after you reordered browser windows with the panel closed; ⇧⌘C copies the URL.
- Holding Return must not act repeatedly. ⌘S, ⌘⌫ and ⇧⌘H must not act on the main window while the panel is open.
- Settings: click the shortcut and press a new one (e.g. ⌃⌥⌘K); the menu bar item shows it and it opens the panel. Pressing Space or ⇧Space alone beeps and keeps recording; Esc cancels and keeps the old one. Turn Off disables it. Relaunch: the choice is kept.
- Settings: toggle the menu bar icon and launch at login; change the refresh interval.
- Menu bar icon: Quick Switcher, Open TabsManager Window (does not create a second window), Refresh Tabs, Settings, Quit.

## Undo checks (use disposable tabs and records)

- Save Snapshot, then ⌘Z: the new records disappear and any record it replaced returns. Edit menu reads "Undo Save N Tabs".
- Hibernate disposable tabs, then ⌘Z: the tabs reopen and the records are removed.
- Close 11 or more disposable tabs, then ⌘Z: a "Reopen N Tabs" confirmation appears. Cancel (or Esc) opens nothing; ⌘Z asks again; confirm reopens them. With 10 or fewer, ⌘Z reopens at once.
- Close Tabs, then ⌘Z: the URLs reopen. Delete Records, then ⌘Z: records return. Open & Remove, then ⌘Z: records return and the opened tabs stay.
- Several actions in a row undo newest first. No Redo is offered.
- Known limitation: reopened tabs open in the browser's front window, not their original window or position.

## Duplicate and website checks

- Open the same URL in 3 tabs; press ⌘D (or Duplicates): 2 tabs are selected and one copy (the active one, if any) is left unselected. Close Tabs removes only the copies.
- With a search active, ⌘D only considers shown tabs.
- Switch Group by Website (⌥⌘2): sections per site with counts, rows show their window, "Select Site" selects that site; chrome:// tabs sit under "Other" last. Switching back keeps the selection and the choice persists after relaunch.
- Right-click a tab → Select Same Website adds the other shown tabs of that site.

## Shortcut checks',

- Check the View and Tabs menus: items are enabled only when something is selected, and each shown shortcut works (⌘1/⌘2, ⌘R, ⌘S, ⇧⌘H, ⌘⌫, ⇧⌘B, ⇧⌘C, ⇧⌘O; on Saved ⌘O, ⌥⌘O).
- ⇧⌘H, ⌘⌫, ⇧⌘O, ⌥⌘O and Delete Records show the same dialog as the toolbar button; Cancel changes nothing.
- Select tabs, press ⇧⌘H, then change the selection while the dialog is open and confirm: only the tabs that were selected when you pressed the shortcut are hibernated.
- Click in the search field, type, press ⌘⌫: it deletes the text and does not close tabs.
- Hover toolbar buttons: tooltips show their shortcuts.

## Search checks

- Type `b:chrome`, `d:github.com`, `w:2`, `is:dup`, `is:active`, `is:yt`, `-word` and `"two words"` in both screens; results narrow as described in the README.
- A query typed in Open Tabs must not change the query in Saved, and vice versa.
- Confirmation dialogs: the confirm button ("Close N Tabs", "Save and Close…", "Delete Records") is no longer red-on-red.

## Performance checks

- Scroll both lists repeatedly, including while Open Tabs refreshes. Unchanged browser snapshots should preserve selection and scroll position.
- Search by title, URL, browser, and accented text; clear search and verify all records return. Search with no matches should keep the list container and show the empty-result overlay.
- Reorder tabs/windows in an extension browser, then refresh. Tab selections should follow stable browser IDs. Safari only preserves identity for unique URLs within the same stable window; ambiguous duplicates are not guessed.
- Window selection respects the search filter. Save Window and Hibernate Window still use the full window, including hidden matches.
- Run `swift test` for large stdout/stderr, timeout/cancellation, identity preservation, unchanged-snapshot caching, and archive-save rollback regressions. These tests do not modify live browser tabs or the real archive.

Known limitation: ad-hoc YouTube queue capture is not supported. YouTube playlist and timestamp data already present in a URL are saved.

Velja must be installed and launched at least once. Its picker is separate from TabsManager's bulk confirmation. A successful handoff only means Velja received the URLs, so TabsManager never removes archive records for this action.

## Browser extension checks (use disposable tabs; once in Firefox or Zen and once in a Chromium browser)

- Install the extension from Settings → Browser Extension (README → Browser extension). The browser then shows Connected; `Logs/bridge.log` shows the connection and tab count.
- Open, close and move a tab in the browser: Open Tabs updates within a second, even with the TabsManager window in the background.
- Show Tab selects the tab and brings its window forward. Try a Zen tab from another workspace.
- Hibernate and Close Tabs close exactly the chosen tabs; Restore opens them in the front window; ⌘Z reopens them.
- Disable the extension: Open Tabs warns that it is not connected; Restore reports that it is not connected and opens nothing.
- Quit the browser, then Restore a record of it: TabsManager asks, launches the browser in the background and opens the tab once the extension connects. With the extension removed, Restore reports after about 20 seconds that it is not installed.

## Show Tab across Desktops

- With Accessibility disabled for TabsManager, Show Tab must explain the required permission before changing the browser. **Open Settings** opens Accessibility; **Open Log** reveals the saved JSON diagnostic.
- Enable TabsManager in Accessibility, quit and reopen it, and leave Screen Recording disabled.

- Put TabsManager on Desktop 1 and a browser window with several tabs on Desktop 2. Show an inactive tab and confirm Desktop 2 becomes active, the correct window is focused, and no duplicate tab opens.
- Keep another window of the same browser on Desktop 1. Repeat with equal-sized windows and different active titles. WindowServer order must not determine which window is chosen.
- Repeat with a minimized window and with a window on a second display.
- Identical titles and bounds must produce an ambiguity error rather than focus the wrong window.

- After any failure, use **Open Log**. The report must identify the failing stage and contain window IDs/bounds, permission state, and matching/activation results, without URLs or title text. A successful attempt replaces the previous failure report.

- Two Safari windows with the same title and equal bounds must report ambiguity rather than focus the wrong one.

- After Show Tab, inspect `~/Library/Application Support/TabsManager/Logs/show-tab.json`. `timingsMilliseconds` records permission checks, tab selection, native window lookup, activation, and Desktop verification, plus the total. Retry counts distinguish a slow browser response from repeated window lookup or a Desktop transition. Failure and cancellation attempts also retain timings. No tab URLs or title text are recorded.
