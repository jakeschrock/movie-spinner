#!/bin/sh
# Saves a screenshot of Rental Roulette as it is on the TV right now (developer mode only).
#
#   roku/tools/screenshot.sh [where-to-save.jpg]
set -eu
ROKU_DIR=$(cd "$(dirname "$0")/.." && pwd)
if [ -f "$ROKU_DIR/.roku-dev" ]; then . "$ROKU_DIR/.roku-dev"; fi
: "${ROKU_IP:?Put ROKU_IP=… in roku/.roku-dev}"
: "${ROKU_PASS:?Put ROKU_PASS=… in roku/.roku-dev}"
OUT=${1:-"$ROKU_DIR/out/screenshot.jpg"}
mkdir -p "$(dirname "$OUT")"

PAGE=$(curl -sS --fail --digest --user "rokudev:$ROKU_PASS" -F "mysubmit=Screenshot" "http://$ROKU_IP/plugin_inspect")
IMG=$(printf '%s' "$PAGE" | grep -o -E 'pkgs/dev\.(jpg|png)' | head -1)
: "${IMG:=pkgs/dev.jpg}"
curl -sS --fail --digest --user "rokudev:$ROKU_PASS" -o "$OUT" "http://$ROKU_IP/$IMG"
echo "$OUT"
