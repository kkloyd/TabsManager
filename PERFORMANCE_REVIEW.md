# TabShelf performance review — 2026-09-07

Reviewed scrolling, search, refresh identity, and browser process handling in 0.3.9. Version 0.3.10 removes focus-dependent search sizing and its animation. The other findings below are recommendations, not changes included in 0.3.10.

## Measurements and limits

A release-optimized Swift benchmark used the local archive's 592 records. It repeated the existing filtering and window-grouping algorithms 25 times per query. It printed only aggregate timings and counts, not saved titles or URLs.

| Query | Three filter passes plus grouping, median | One filter pass plus grouping, median |
| --- | ---: | ---: |
| Empty | 0.13 ms | 0.13 ms |
| `youtube` | 3.42 ms | 1.55 ms |
| `spring` | 4.43 ms | 1.48 ms |
| No matching text | 4.51 ms | 1.52 ms |

Three passes represent the archive view, window grouping, and header independently asking for filtered data. SwiftUI can evaluate these consumers at different times; these numbers are not measured latency per keystroke or frame. They exclude layout, rendering, and browser scanning. They establish avoidable computation but do not prove the cause of intermittent scrolling lag. No Instruments frame trace was captured.

## AppModel.swift:35–94 — repeated filtering and sorting

**Rule:** Keep repeated transformations out of view evaluation.

`filteredOpenTabs`, `filteredArchivedTabs`, `openWindowGroups`, and `archivedWindowGroups` are computed properties. Each access repeats work on the main actor. The archive header also filters the entire collection just to decide whether Select All should be disabled. Changes to selection and refresh state can evaluate the parent views again.

Before: each consumer calls `filter`, while window-group consumers also group and sort.

Recommended after: compute one result snapshot per source-data/query change, with explicit invalidation after loading, saving, deleting, rollback, and refresh. Expose the filtered records and groups from that snapshot. Selection-only changes should reuse it. Preserve the current localized matching behavior.

Start with reuse rather than adding a typing delay. A single measured filter/group pass is about 1.5 ms at the current archive size. Consider a short cancellable debounce only if larger datasets or rendering measurements justify it; clearing search should remain immediate.

## ActiveTabsView.swift:17–61; AppModel.swift:163–215 — refresh invalidates the list's parent

**Rule:** Restrict view dependencies to the state they need.

The parent view reads `isRefreshing`, which toggles twice per scan, as well as selection and tab data. It also builds the grouped list. Separate the list content from the loading/toolbar state so a scan status change does not require recomputing that list body.

Before: one parent owns the loading conditions, list construction, and toolbar state.

Recommended after: a dedicated list view consumes cached groups and selection; loading and refresh controls observe scan state separately.

An isolated check with the installed Swift compiler confirmed that assigning a newly allocated but equal array to an `@Observable` property does **not** notify observers. An explicit equality guard around every `openTabs` assignment is therefore not the primary fix. Browser reads and archive I/O already run on separate actors, not the main actor.

## OpenTabRefreshKey.swift:4–14 — row identity depends on position

**Rule:** Use stable identity for rows across refreshes.

The refresh key includes window index, tab index, and URL. Closing or moving an earlier tab changes the keys of later tabs. The next scan then gives those tabs new UUIDs. This can recreate rows, lose selection, and disturb scroll position even though the underlying browser tabs still exist. Window groups also use positional window indexes.

Before: `(browser, windowIndex, tabIndex, url)` identifies a row for refresh matching.

Recommended after: use `(browser, browserTabID)` for Chromium-family tabs and stable browser window IDs for window groups. Safari needs a conservative fallback because it does not expose tab IDs: match only unambiguous URLs within stable windows and handle duplicates explicitly. Do not merge separate tabs sharing a URL.

This is a strong candidate for jumps after tab/window changes. It does not explain every scroll hitch when browser state is unchanged.

## BrowserAutomation.swift:243–264 — process output can deadlock

**Rule:** Drain child-process output while the process is running.

The process helper calls `waitUntilExit()` before reading stdout and stderr. If either pipe fills, the child can block writing while the parent waits for its exit. The browser automation actor then cannot service subsequent queued requests. The same helper handles reading, activation, closing, and restoring.

Before: start process, wait for exit, then read both pipes.

Recommended after: drain stdout and stderr concurrently while the process runs, then await termination and both reads. Add bounded cancellation/timeout handling and verify with a disposable child process that produces output larger than pipe capacity. No real browser tabs need to be closed to test this.

This is a code-level deadlock risk, not a reproduced deadlock in this review. It primarily threatens scan/action completion rather than directly blocking the main thread.

## SearchToolbarItem.swift; SearchToolbarField.swift; Design.swift — fixed in 0.3.10

Removed the focus binding, focus-dependent widths, and 0.22-second layout animation. The preferred width remains 560 points, compressing toward 300 points when window space is limited. Focus and typing no longer resize the toolbar item. Command-F and the native focus ring remain.

Validation: release build succeeded; the installed app's signature and version were checked; Command-F, typing, filtering, clearing, and unchanged focus width were verified on both Open Tabs and Tab Shelf. Core behavior was unchanged; the core test suite was not rerun for this UI-only patch.

## Recommended order

1. Fix process pipe draining to prevent large scans from stalling.
2. Preserve tab/window identity across refreshes to reduce row recreation and selection loss.
3. Cache search/group results and isolate list rendering from refresh status.
4. Capture a SwiftUI/Time Profiler trace while fast scrolling. Investigate row text/layout costs only if the trace identifies them; avoid replacing the native List without evidence.
