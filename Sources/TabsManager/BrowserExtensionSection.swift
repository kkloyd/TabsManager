import AppKit
import SwiftUI
import TabsManagerCore

/// Settings → Browser Extension: which browsers have the TabsManager Bridge extension
/// connected, and a button that starts installing it in each.
struct BrowserExtensionSection: View {
    let model: AppModel
    @State private var installed: [BrowserID] = []
    @State private var chromiumSteps: BrowserID?
    @State private var installError: String?

    var body: some View {
        Section("Browser Extension") {
            ForEach(installed) { browser in
                LabeledContent {
                    Button("Install Extension…") { install(in: browser) }
                } label: {
                    Text(browser.displayName)
                    status(of: browser)
                }
            }
            if let browser = chromiumSteps {
                Text("""
                In \(browser.displayName): turn on Developer mode on the Extensions page, click Load unpacked, \
                press ⌘⇧G, paste the folder path (it is on the clipboard) and press Return, then click Select.
                """)
                .font(.callout)
            }
            if let installError {
                Text(installError).foregroundStyle(.red)
            }
            Text("Every browser but Safari reads and controls its tabs through this extension. Safari uses AppleScript and needs no extension.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .onAppear {
            installed = BrowserID.allCases.filter { $0.usesExtensionBridge && $0.applicationURL != nil }
        }
    }

    @ViewBuilder
    private func status(of browser: BrowserID) -> some View {
        if model.bridgeConnected.contains(browser) {
            Text("Connected").foregroundStyle(.green)
        } else if model.runningBrowsers.contains(browser) {
            Text("Running, extension not connected").foregroundStyle(.orange)
        } else {
            Text("Not running")
        }
    }

    private func install(in browser: BrowserID) {
        installError = nil
        chromiumSteps = nil
        guard let appURL = browser.applicationURL else { return }
        // The browser may have been installed or first run after TabsManager launched.
        NativeHostInstaller.install()
        let configuration = NSWorkspace.OpenConfiguration()
        switch browser.extensionFamily {
        case .gecko:
            // Opening the signed .xpi in the browser shows its Add extension prompt.
            let xpi = NativeHostInstaller.signedGeckoExtensionURL
            guard FileManager.default.fileExists(atPath: xpi.path(percentEncoded: false)) else {
                installError = "This build has no signed extension. Sign it with Packaging/sign-extension.sh and reinstall (see the README)."
                return
            }
            NSWorkspace.shared.open([xpi], withApplicationAt: appURL, configuration: configuration)
        case .chromium:
            let folder = NativeHostInstaller.chromiumExtensionURL()
            guard FileManager.default.fileExists(atPath: folder.appending(path: "manifest.json").path(percentEncoded: false)) else {
                installError = "The extension folder is missing. Reinstall TabsManager."
                return
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(folder.path(percentEncoded: false), forType: .string)
            if let page = browser.extensionsPageURL {
                NSWorkspace.shared.open([page], withApplicationAt: appURL, configuration: configuration)
            }
            chromiumSteps = browser
        case nil:
            break
        }
    }
}
