#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="$PWD/DellBar.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.rodrigo.DellBar</string>
<key>CFBundleName</key><string>DellBar</string>
<key>CFBundleExecutable</key><string>DellBar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>13</string>
<key>CFBundleShortVersionString</key><string>1.4.1</string>
<key>CFBundleLocalizations</key><array><string>pt-BR</string><string>pt</string><string>en</string></array>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
mkdir -p cache
for arch in x86_64 arm64; do
  swiftc -target "$arch-apple-macosx26.0" -O -module-cache-path "$PWD/cache" main.swift Shortcut.swift Catalog.swift WindowPreview.swift -framework ScreenCaptureKit -framework ApplicationServices -o "cache/DellBar-$arch"
done
lipo -create cache/DellBar-x86_64 cache/DellBar-arm64 -output "$app/Contents/MacOS/DellBar"
codesign -fs - "$app"
codesign --verify --strict "$app"
