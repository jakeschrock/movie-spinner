#!/bin/sh
# Installs (or updates) Rental Roulette on your Roku over Wi-Fi. Developer mode must be on.
#
#   roku/tools/sideload.sh
#
# It reads your Roku's address and developer password from roku/.roku-dev (kept off git):
#   ROKU_IP=192.168.1.x (shown on the Developer Settings screen)
#   ROKU_PASS=the-password-you-chose
set -eu
ROKU_DIR=$(cd "$(dirname "$0")/.." && pwd)
if [ -f "$ROKU_DIR/.roku-dev" ]; then . "$ROKU_DIR/.roku-dev"; fi
: "${ROKU_IP:?Put ROKU_IP=… in roku/.roku-dev}"
: "${ROKU_PASS:?Put ROKU_PASS=… in roku/.roku-dev}"

ZIP="$ROKU_DIR/out/rental-roulette.zip"
mkdir -p "$ROKU_DIR/out"
rm -f "$ZIP"
(cd "$ROKU_DIR/app" && zip -q -r -X "$ZIP" . -x '.*' -x '*/.*')
echo "Packed $(du -k "$ZIP" | cut -f1) KB"

curl -sS --fail --digest --user "rokudev:$ROKU_PASS" \
  -F "mysubmit=Install" -F "archive=@$ZIP" \
  "http://$ROKU_IP/plugin_install" \
  | grep -o -E 'Install Success[^<"]*|Identical to previous version[^<"]*|Install Failure[^<"]*|[Ee]rror[^<"]{0,120}' \
  | sort -u || true
