#!/bin/bash
# Draws the popover pictures the website, docs and README show (site/media/looks) with the app's own views.
# Needs cwebp (brew install webp). Uses a scratch folder: your spotters and a running Spotter are untouched.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/png"
SPOTTER_DIR="$TMP/config/spotters" SPOTTER_LOOKS="$TMP/png" swift test --filter LookPictures
for f in "$TMP"/png/*.png; do cwebp -quiet -q 90 "$f" -o "site/media/looks/$(basename "$f" .png).webp" & done; wait
echo "$(ls "$TMP"/png | wc -l | tr -d ' ') pictures in site/media/looks"
