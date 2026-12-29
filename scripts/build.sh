#!/bin/bash
# Builds dist/OC FanCurve.app and dist/fancurved.
set -euo pipefail
cd "$(dirname "$0")/.."
version=${VERSION:-$(git describe --tags --match "v*" 2>/dev/null || echo 0.0.0)}
version=${version#v}
swift build -c release
bin=$(swift build -c release --show-bin-path)
app="dist/OC FanCurve.app"
rm -rf dist
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -R Resources/*.lproj "$app/Contents/Resources/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"   # made by scripts/icon.swift
cp "$bin/FanCurveApp" "$app/Contents/MacOS/FanCurve"
cp "$bin/fancurved" dist/fancurved
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>ko</string><string>ja</string></array>
<key>CFBundleExecutable</key><string>FanCurve</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleIdentifier</key><string>local.fancurve</string>
<key>CFBundleName</key><string>OC FanCurve</string>
<key>CFBundleDisplayName</key><string>OC FanCurve</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - "$app"
codesign --force --sign - dist/fancurved
