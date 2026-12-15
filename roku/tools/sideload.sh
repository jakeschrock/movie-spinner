#!/bin/sh
# Installs (or updates) Rental Roulette over Wi-Fi on your Roku TVs. Developer mode must be on.
#
#   roku/tools/sideload.sh            every TV in roku/.roku-dev
#   roku/tools/sideload.sh bedroom    only the TVs you name
#
# Installing opens Rental Roulette on the TV, so when you don't name TVs, one that's busy in another app
# (say, playing Netflix) is skipped. Name it to install there anyway.
set -eu
ROKU_DIR=$(cd "$(dirname "$0")/.." && pwd)
. "$ROKU_DIR/tools/tvs.sh"

for want in "$@"; do
  if [ -z "$(list_tvs "$want")" ]; then
    echo "No TV called \"$want\" in roku/.roku-dev. It has: $(tv_names)" >&2
    exit 1
  fi
done
TVS=$(list_tvs "$@")
if [ -z "$TVS" ]; then echo "No TVs in roku/.roku-dev" >&2; exit 1; fi

ZIP="$ROKU_DIR/out/rental-roulette.zip"
mkdir -p "$ROKU_DIR/out"
rm -f "$ZIP"
(cd "$ROKU_DIR/app" && zip -q -r -X "$ZIP" . -x '.*' -x '*/.*')
echo "Packed $(du -k "$ZIP" | cut -f1) KB"

FAILED=0
while read -r name ip pass; do
  if [ $# -eq 0 ]; then
    # The home screen (type "home", or no id on older Roku OS) and our own app (id "dev") are fine to replace;
    # anything else means someone's using the TV.
    APP=$(curl -s -m 4 "http://$ip:8060/query/active-app" </dev/null | grep -o '<app id="[^"]*"[^>]*>[^<]*' || true)
    case "$APP" in
      '' | '<app id="dev"'* | *'type="home"'*) ;;
      *) echo "$name: skipped, it's on ${APP##*>} right now (to install anyway: roku/tools/sideload.sh $name)"
         continue ;;
    esac
  fi
  if RESULT=$(curl -sS --fail --digest --user "rokudev:$pass" --connect-timeout 5 -m 120 \
      -F "mysubmit=Install" -F "archive=@$ZIP" "http://$ip/plugin_install" </dev/null 2>&1); then
    # The page lists its messages as JSON: {"text":"Install Success.","type":"success"}, type "error" when it failed.
    MSG=$(printf '%s' "$RESULT" | grep -o '"text":"[^"]*"' | sed -e 's/^"text":"//' -e 's/"$//' | tr '\n' ' ' || true)
    if [ -z "$MSG" ]; then
      MSG=$(printf '%s' "$RESULT" \
        | grep -o -E 'Install Success[^<"]*|Identical to previous version[^<"]*|Install Failure[^<"]*' \
        | sort -u | tr '\n' ' ' || true)
    fi
    echo "$name: ${MSG:-sent, but the TV gave no result}"
    case "$RESULT" in *'"type":"error"'* | *'Install Failure'*) FAILED=1 ;; esac
  else
    echo "$name: couldn't install (${RESULT##*curl: }). Is it on, in developer mode, and is the password right?"
    FAILED=1
  fi
done <<EOF
$TVS
EOF
exit $FAILED
