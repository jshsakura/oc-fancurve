#!/bin/bash
# package.sh v1.2.3 : zips a finished build the way the updater and get.sh expect it.
set -euo pipefail
cd "$(dirname "$0")/.."
tag=$1
stage=$(mktemp -d)
mkdir "$stage/oc-fancurve"
cp -R dist scripts README*.md "$stage/oc-fancurve/"
rm -f "oc-fancurve-$tag.zip"
ditto -c -k --keepParent "$stage/oc-fancurve" "oc-fancurve-$tag.zip"
rm -rf "$stage"
echo "oc-fancurve-$tag.zip"
