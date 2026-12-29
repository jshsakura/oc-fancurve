#!/bin/bash
# Everything CI verifies; needs no fans. Run after build.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
app="dist/OC FanCurve.app"
.build/release/selftest --no-hardware
for f in scripts/*.sh; do bash -n "$f"; done
plutil -lint "$app/Contents/Info.plist" Resources/*.lproj/*.strings
keys() { plutil -convert json -o - "Resources/$1.lproj/Localizable.strings" | python3 -c 'import json,sys; print(*sorted(json.load(sys.stdin)), sep="\n")'; }
for l in ko ja; do diff <(keys en) <(keys $l) || { echo "$l: translation keys differ"; exit 1; }; done
codesign --verify --strict "$app"
codesign --verify --strict dist/fancurved
echo "all checks passed"
