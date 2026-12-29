#!/bin/bash
# Root half of install.sh: puts the daemon in place and starts it.
set -euo pipefail
src=$1
label=local.fancurve.daemon
plist=/Library/LaunchDaemons/$label.plist
launchctl bootout system/$label 2>/dev/null && sleep 1 || true
mkdir -p /Library/PrivilegedHelperTools
install -o root -g wheel -m 755 "$src" /Library/PrivilegedHelperTools/$label
cat > "$plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>/Library/PrivilegedHelperTools/$label</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>StandardOutPath</key><string>/var/log/fancurve.log</string>
<key>StandardErrorPath</key><string>/var/log/fancurve.log</string>
</dict></plist>
P
chown root:wheel "$plist"; chmod 644 "$plist"
launchctl bootstrap system "$plist"
