import AppKit
import TabsManagerCore

/// Reading, showing and handing off browser tabs.
extension AppModel {
    func showTab(_ tab: OpenTab) async {
        guard !isShowingTab else { return }
        isShowingTab = true
        defer { isShowingTab = false }

        do {
            try await automation.activate(tab)
            statusMessage = "Showing tab in \(tab.browser.displayName)"
        } catch {
            let failure = error as? TabActivationFailure
            alert = AppAlert(
                title: "Could not show tab", message: error.localizedDescription,
                diagnosticURL: failure?.diagnosticURL,
                settingsURL: failure?.needsAccessibility == true
                    ? URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") : nil
            )
        }
    }

    func openWithVelja(_ urls: [URL]) async {
        guard !urls.isEmpty, !isOpeningWithVelja else { return }
        isOpeningWithVelja = true
        defer { isOpeningWithVelja = false }

        do {
            let request = try VeljaRequest.openURL(for: urls)
            guard let applicationURL = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: VeljaRequest.bundleIdentifier
            ) else {
                alert = AppAlert(
                    title: "Velja not found",
                    message: "Install Velja in Applications and launch it once, then try again. No links were sent."
                )
                return
            }

            _ = try await NSWorkspace.shared.open(
                [request],
                withApplicationAt: applicationURL,
                configuration: NSWorkspace.OpenConfiguration()
            )
            // Handoff does not prove the user picked a browser: never delete archive records.
            statusMessage = "Sent \(urls.count) links to Velja. Choose a browser there."
        } catch {
            show(error: error, title: "Could not open with Velja")
        }
    }

    /// Reads open tabs. With `only`, just those browsers are read and the other
    /// browsers' tabs are kept as they were (used around closes, where speed matters).
    func refreshTabs(only browsers: Set<BrowserID>? = nil, preserveExistingIfEmpty: Bool = false) async {
        guard !isRefreshing else { return }

        isRefreshing = true
        defer {
            isRefreshing = false
            if Task.isCancelled && statusMessage == "Reading tabs…" {
                statusMessage = "Found \(openTabs.count) open tabs"
            }
        }
        statusMessage = "Reading tabs…"
        let existingTabs = browsers.map { only in openTabs.filter { only.contains($0.browser) } } ?? openTabs

        let running = runningBundleIDs()
        runningBrowsers = BrowserID.allCases
            .filter { running.contains($0.bundleIdentifier) }
            .map(BrowserDescriptor.init)

        let readableBrowsers = runningBrowsers.filter {
            $0.browser.supportsAppleScriptTabReading && browsers?.contains($0.browser) ?? true
        }
        let result = await automation.readTabs(from: readableBrowsers)
        guard !Task.isCancelled else { return }
        if !(preserveExistingIfEmpty && result.0.isEmpty && !existingTabs.isEmpty) {
            applyOpenSnapshot(result.0, replacing: browsers)
        }
        // A partial read only adds warnings; the full read owns the list.
        guard browsers == nil else {
            scanWarnings += result.1.filter { !scanWarnings.contains($0) }
            statusMessage = "Found \(openTabs.count) open tabs"
            return
        }
        scanWarnings = result.1
        if runningBrowsers.contains(where: { $0.browser == .firefox }) {
            scanWarnings.append(
                "Firefox is running, but reading its tabs requires the planned Firefox bridge."
            )
        }
        statusMessage = "Found \(openTabs.count) open tabs"
    }

    /// `replacing` limits the update to those browsers; nil replaces everything.
    func applyOpenSnapshot(_ tabs: [OpenTab], replacing browsers: Set<BrowserID>? = nil) {
        let previous = browsers.map { only in openTabs.filter { only.contains($0.browser) } } ?? openTabs
        let kept = browsers.map { only in openTabs.filter { !only.contains($0.browser) } } ?? []
        let refreshed = tabs.filter { browsers?.contains($0.browser) ?? true }
        openTabs = (kept + TabIdentity.preservingIDs(in: refreshed, from: previous)).sorted {
            ($0.browser.displayName, $0.windowIndex, $0.tabIndex)
                < ($1.browser.displayName, $1.windowIndex, $1.tabIndex)
        }
        selectedOpenTabIDs = selectedOpenTabIDs.intersection(openTabs.map(\.id))
    }
}
