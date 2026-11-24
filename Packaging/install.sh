#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP=/Applications/TabShelf.app
osascript -e 'quit app "TabShelf"' 2>/dev/null || true
sleep 1
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/TabShelf "$APP/Contents/MacOS/TabShelf"
cp Packaging/Info.plist "$APP/Contents/Info.plist"
cp Packaging/TESTING.md "$APP/Contents/Resources/TESTING.md"
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Installed $(defaults read "$APP/Contents/Info" CFBundleShortVersionString) ($(defaults read "$APP/Contents/Info" CFBundleVersion))"
