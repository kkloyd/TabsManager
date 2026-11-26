import ServiceManagement
import SwiftUI
import TabsManagerCore

enum SettingsKey {
    static let showMenuBarIcon = "showMenuBarIcon"
    static let autoRefreshSeconds = "autoRefreshSeconds"
    static let defaultAutoRefreshSeconds = 5
}

struct SettingsView: View {
    @Bindable var hotKey: GlobalHotKey
    let model: AppModel
    @AppStorage(SettingsKey.showMenuBarIcon) private var showMenuBarIcon = true
    @AppStorage(SettingsKey.autoRefreshSeconds) private var autoRefreshSeconds =
        SettingsKey.defaultAutoRefreshSeconds
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Quick Switcher") {
                LabeledContent("Shortcut") { ShortcutRecorder(hotKey: hotKey) }
                if hotKey.registrationFailed {
                    Text("This shortcut could not be registered. Another app may be using it.")
                        .foregroundStyle(.red)
                }
                Text("If nothing happens when you press it, another app is probably taking it. ⌃Space and ⌃⌥Space switch input sources in macOS; ⌥Space is used by some code editors.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Firefox and Zen") {
                ForEach([BrowserID.firefox, .zen]) { browser in
                    LabeledContent(browser.displayName) {
                        Text(model.bridgeConnected.contains(browser) ? "Connected" : "Not connected")
                            .foregroundStyle(model.bridgeConnected.contains(browser) ? .green : .secondary)
                    }
                }
                Text("These browsers need the TabsManager Bridge extension. To try it: open about:debugging in the browser, choose This Firefox → Load Temporary Add-on…, and pick manifest.json from the extension folder. A temporary add-on is removed when the browser quits; a signed one stays (see the README).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Show Extension Folder") {
                    let manifest = NativeHostInstaller.extensionURL.appending(path: "manifest.json")
                    NSWorkspace.shared.activateFileViewerSelecting([manifest])
                }
            }

            Section("General") {
                Toggle("Show menu bar icon", isOn: $showMenuBarIcon)
                Toggle("Launch at login", isOn: launchAtLogin)
                if loginStatus == .requiresApproval {
                    Text("Approve TabsManager in System Settings → General → Login Items.")
                        .foregroundStyle(.secondary)
                }
                if let loginError {
                    Text(loginError).foregroundStyle(.red)
                }
                Picker("Refresh open tabs every", selection: $autoRefreshSeconds) {
                    ForEach([3, 5, 10], id: \.self) { Text("\($0) seconds").tag($0) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { loginStatus = SMAppService.mainApp.status }
    }

    private var launchAtLogin: Binding<Bool> {
        Binding(
            get: { loginStatus == .enabled || loginStatus == .requiresApproval },
            set: { enabled in
                loginError = nil
                do {
                    if enabled {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    loginError = error.localizedDescription
                }
                loginStatus = SMAppService.mainApp.status
            }
        )
    }
}
