#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
# Sign with "TabsManager Dev" when Packaging/make-signing-cert.sh created it: then macOS
# keeps Accessibility and Automation (Safari) across rebuilds. Otherwise sign ad hoc.
if [[ -z "${SIGN_IDENTITY:-}" ]] && security find-certificate -c "TabsManager Dev" >/dev/null 2>&1; then
  SIGN_IDENTITY="TabsManager Dev"
fi
swift build -c release
APP=/Applications/TabsManager.app
osascript -e 'quit app "TabsManager"' 2>/dev/null || true

# The app was called TabShelf up to build 32. Quit and remove that copy so its hotkey and
# login item don't run next to this one. TabsManager moves its data on first launch.
OLD_APP=/Applications/TabShelf.app
if [[ -d "$OLD_APP" ]]; then
  osascript -e 'quit app "TabShelf"' 2>/dev/null || true
  sleep 1
  rm -rf "$OLD_APP"
  tccutil reset Accessibility com.codex.tabshelf >/dev/null 2>&1 || true
  tccutil reset AppleEvents com.codex.tabshelf >/dev/null 2>&1 || true
  echo "Removed the old TabShelf.app"
fi

sleep 1
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Helpers"
cp .build/release/TabsManager "$APP/Contents/MacOS/TabsManager"
# Every browser but Safari starts this helper through its native messaging manifest.
cp .build/release/TabsManagerBridge "$APP/Contents/Helpers/TabsManagerBridge"
# The extension: unpacked for Chromium browsers (the app copies it to Application Support
# for Load unpacked), and the newest Mozilla-signed .xpi for Firefox and Zen, if any.
Packaging/build-extensions.sh
rm -rf "$APP/Contents/Resources/FirefoxExtension" "$APP/Contents/Resources/Extensions"
mkdir -p "$APP/Contents/Resources/Extensions"
cp -R .build/extensions/chromium "$APP/Contents/Resources/Extensions/Chromium"
XPI=$(ls -t BrowserExtension/dist/*.xpi 2>/dev/null | head -1 || true)
if [[ -n "$XPI" ]]; then
  cp "$XPI" "$APP/Contents/Resources/Extensions/TabsManagerBridge.xpi"
  for source in BrowserExtension/src/background.js BrowserExtension/src/manifest.firefox.json; do
    if [[ "$source" -nt "$XPI" ]]; then
      echo "Warning: $source is newer than $XPI. Raise the version and run Packaging/sign-extension.sh."
      break
    fi
  done
else
  echo "No signed .xpi in BrowserExtension/dist: Firefox and Zen cannot install the extension from Settings"
fi
cp Packaging/Info.plist "$APP/Contents/Info.plist"
cp Packaging/TESTING.md "$APP/Contents/Resources/TESTING.md"
cp Packaging/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP/Contents/Helpers/TabsManagerBridge"
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
# Make Finder and the Dock read the icon again instead of a cached one.
touch "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"
echo "Signed with ${SIGN_IDENTITY:-ad hoc signature}"
echo "Installed $(defaults read "$APP/Contents/Info" CFBundleShortVersionString) ($(defaults read "$APP/Contents/Info" CFBundleVersion))"
