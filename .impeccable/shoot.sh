#!/bin/bash
# Usage: shoot.sh <out-dir> <width> <height> <spotter:look>...   (screenshots demo.html via headless Chrome)
OUT=$1; W=$2; H=$3; shift 3; mkdir -p "$OUT"
CH="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
for spec in "$@"; do
  panel=${spec%%:*}; theme=${spec##*:}
  "$CH" --headless=new --disable-gpu --hide-scrollbars --window-size=$W,$H --virtual-time-budget=6000 \
    --enable-logging=stderr --v=0 --screenshot="$OUT/$panel-$theme-$W.png" \
    "http://127.0.0.1:8791/demo.html?open=$panel&look=$theme" 2>&1 | grep -i -E 'console|uncaught|error' | grep -v -i -E 'gpu|dbus|sandbox|fontconfig' | head -5
done
ls "$OUT"
