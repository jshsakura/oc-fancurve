#!/bin/bash
# Installs the daemon and the menu bar app. Asks for everything it needs in dialogs.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -x dist/fancurved ] || scripts/build.sh
case "$(defaults read -g AppleLanguages 2>/dev/null | sed -n '2s/[^a-z]*\([a-z]*\).*/\1/p')" in
  ko) ask="Macs Fan Control을 종료하고 OC FanCurve로 바꿀까요?"; cancel="취소"; go="종료하고 계속"
      stuck="Macs Fan Control이 종료되지 않아 중단합니다."; auth="OC FanCurve 팬 제어 데몬을 설치합니다."; done="설치 완료" ;;
  ja) ask="Macs Fan Controlを終了してOC FanCurveに切り替えますか？"; cancel="キャンセル"; go="終了して続ける"
      stuck="Macs Fan Controlが終了しないため中止します。"; auth="OC FanCurveのファン制御デーモンをインストールします。"; done="インストール完了" ;;
  *)  ask="Quit Macs Fan Control and switch to OC FanCurve?"; cancel="Cancel"; go="Quit and Continue"
      stuck="Macs Fan Control did not quit, stopping."; auth="OC FanCurve will install its fan control daemon."; done="Installed" ;;
esac
if pgrep -x "Macs Fan Control" >/dev/null; then
  osascript - "$ask" "$cancel" "$go" >/dev/null <<'A'
on run argv
  display dialog (item 1 of argv) with title "OC FanCurve" buttons {item 2 of argv, item 3 of argv} default button 2 cancel button 1
end run
A
  osascript -e 'tell application id "com.crystalidea.macsfancontrol" to quit'
  for _ in {1..15}; do pgrep -x "Macs Fan Control" >/dev/null || break; sleep 1; done
  if pgrep -x "Macs Fan Control" >/dev/null; then echo "$stuck"; exit 1; fi
fi
# No password needed when the daemon itself hasn't changed.
label=local.fancurve.daemon
if ! cmp -s dist/fancurved /Library/PrivilegedHelperTools/$label || ! launchctl print system/$label >/dev/null 2>&1; then
osascript - "$PWD/scripts/install-root.sh" "$PWD/dist/fancurved" "$auth" <<'A'
on run argv
  do shell script "/bin/bash " & quoted form of item 1 of argv & " " & quoted form of item 2 of argv with prompt (item 3 of argv) with administrator privileges
end run
A
fi
scripts/install-app.sh
echo "$done"
