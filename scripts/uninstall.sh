#!/bin/bash
# Stops the daemon (which hands the fans back to macOS) and removes everything.
set -uo pipefail
label=local.fancurve.daemon
bin=/Library/PrivilegedHelperTools/$label
sudo launchctl bootout system/$label
sleep 1
[ -x "$bin" ] && sudo "$bin" --restore
sudo rm -f "$bin" /Library/LaunchDaemons/$label.plist /var/log/fancurve.log /var/run/fancurve.sock
sudo rm -rf "/Library/Application Support/FanCurve"
launchctl bootout gui/$UID/local.fancurve
rm -f ~/Library/LaunchAgents/local.fancurve.plist
rm -rf ~/Applications/"OC FanCurve.app"
echo "제거 완료 / Uninstalled / アンインストール完了"
