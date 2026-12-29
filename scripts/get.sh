#!/bin/bash
# curl -fsSL https://raw.githubusercontent.com/jshsakura/oc-fancurve/main/scripts/get.sh | bash
# Downloads the latest release and installs it.
set -euo pipefail
main() {
  [ "$(uname -m)" = arm64 ] || { echo "Apple Silicon only."; exit 1; }
  local repo=https://github.com/jshsakura/oc-fancurve tag dir
  tag=$(curl -fsSI -o /dev/null -w '%{redirect_url}' "$repo/releases/latest")
  tag=${tag##*/}
  case $tag in v[0-9]*) ;; *) echo "No release found."; exit 1 ;; esac
  dir=$(mktemp -d)
  trap "rm -rf '$dir'" EXIT
  curl -fL --progress-bar -o "$dir/a.zip" "$repo/releases/download/$tag/oc-fancurve-$tag.zip"
  ditto -x -k "$dir/a.zip" "$dir"
  bash "$dir/oc-fancurve/scripts/install.sh"
}
main
