#!/bin/bash
# Installs or updates just the menu bar app (no password).
set -euo pipefail
cd "$(dirname "$0")/.."
# Menu bar app, started now and at every login.
agent=~/Library/LaunchAgents/local.fancurve.plist
launchctl bootout gui/$UID/local.fancurve 2>/dev/null && sleep 1 || true
mkdir -p ~/Applications ~/Library/LaunchAgents
rm -rf ~/Applications/FanCurve.app ~/Applications/"OC FanCurve.app"   # first is the old name
cp -R "dist/OC FanCurve.app" ~/Applications/
cat > "$agent" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>local.fancurve</string>
<key>ProgramArguments</key><array><string>$HOME/Applications/OC FanCurve.app/Contents/MacOS/FanCurve</string></array>
<key>RunAtLoad</key><true/>
</dict></plist>
P
launchctl bootstrap gui/$UID "$agent"
