#!/bin/sh
# Saves a screenshot of Rental Roulette as it is on a TV right now (developer mode only).
#
#   roku/tools/screenshot.sh [tv-name] [where-to-save.jpg]
#
# Without a name it uses the first TV in roku/.roku-dev.
set -eu
ROKU_DIR=$(cd "$(dirname "$0")/.." && pwd)
. "$ROKU_DIR/tools/tvs.sh"

TV=""
if [ $# -gt 0 ]; then TV=$(list_tvs "$1"); fi
if [ -n "$TV" ]; then shift; else TV=$(list_tvs | head -n 1); fi
if [ -z "$TV" ]; then echo "No TVs in roku/.roku-dev" >&2; exit 1; fi
read -r NAME ROKU_IP ROKU_PASS <<EOF
$TV
EOF
OUT=${1:-"$ROKU_DIR/out/screenshot-$NAME.jpg"}
mkdir -p "$(dirname "$OUT")"

PAGE=$(curl -sS --fail --digest --user "rokudev:$ROKU_PASS" -F "mysubmit=Screenshot" "http://$ROKU_IP/plugin_inspect")
IMG=$(printf '%s' "$PAGE" | grep -o -E 'pkgs/dev\.(jpg|png)' | head -1)
: "${IMG:=pkgs/dev.jpg}"
curl -sS --fail --digest --user "rokudev:$ROKU_PASS" -o "$OUT" "http://$ROKU_IP/$IMG"
echo "$OUT"
