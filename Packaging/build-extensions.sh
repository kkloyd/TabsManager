#!/bin/zsh
# Assembles the TabsManager Bridge extension for both browser families from BrowserExtension/src:
#   .build/extensions/firefox   Firefox and Zen (Manifest V2; signed on AMO by sign-extension.sh)
#   .build/extensions/chromium  Chrome, Chromium, Helium, Edge, Brave, Vivaldi, Opera (Manifest V3,
#                               loaded unpacked; the manifest "key" fixes its ID)
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=.build/extensions
for family in firefox chromium; do
  rm -rf "$OUT/$family"
  mkdir -p "$OUT/$family"
  cp BrowserExtension/src/background.js BrowserExtension/src/icon-48.png BrowserExtension/src/icon-96.png "$OUT/$family/"
  cp "BrowserExtension/src/manifest.$family.json" "$OUT/$family/manifest.json"
done
