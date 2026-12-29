#!/bin/bash
# Installs the daemon and the menu bar app. Asks for everything it needs in dialogs.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -x dist/fancurved ] || scripts/build.sh
if pgrep -x "Macs Fan Control" >/dev/null; then
  osascript -e 'display dialog "Macs Fan Control을 종료하고 OC FanCurve로 바꿀까요?" with title "OC FanCurve 설치" buttons {"취소", "종료하고 계속"} default button 2 cancel button 1' >/dev/null
  osascript -e 'tell application id "com.crystalidea.macsfancontrol" to quit'
  for _ in {1..15}; do pgrep -x "Macs Fan Control" >/dev/null || break; sleep 1; done
  if pgrep -x "Macs Fan Control" >/dev/null; then echo "Macs Fan Control이 종료되지 않아 중단합니다."; exit 1; fi
fi
osascript - "$PWD/scripts/install-root.sh" "$PWD/dist/fancurved" <<'A'
on run argv
  do shell script "/bin/bash " & quoted form of item 1 of argv & " " & quoted form of item 2 of argv with prompt "OC FanCurve 팬 제어 데몬을 설치합니다." with administrator privileges
end run
A
scripts/install-app.sh
echo "설치 완료"
