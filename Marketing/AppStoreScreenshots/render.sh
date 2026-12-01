#!/bin/zsh
# Render Netpause App Store posters (9 languages).
# Poster sources live in ../src; outputs are written next to this script.
#   mac-<lang>/   2880 × 1800   (macOS 16:10, rendered at 3× from a 960 × 600 canvas)
# <lang> is one of hans hant ja en es de fr pt ko.
set -euo pipefail

cd "$(dirname "$0")"

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
# Isolated profile so renders don't collide with a running Chrome instance.
PROFILE="$(mktemp -d)"
trap 'rm -rf "$PROFILE"' EXIT

render() {
  local name="$1" lang="$2"
  mkdir -p "mac-$lang"
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars \
    --user-data-dir="$PROFILE" --no-first-run --no-default-browser-check \
    --force-device-scale-factor=3 --window-size=960,600 \
    --virtual-time-budget=4000 \
    --screenshot="mac-$lang/${name}.png" \
    "file://$PWD/../src/$lang/mac/${name}.html" 2>/dev/null
}

posters=(01-per-app-control 02-connection-log 03-block-by-default 04-self-check-repair)
langs=(hans hant ja en es de fr pt ko)

for lang in $langs; do
  for name in $posters; do
    render "$name" "$lang"
    echo "rendered mac-$lang/${name}.png"
  done
done
