#!/usr/bin/env bash
# Rendert einen Screenshot mit Xvfb und Mesa (llvmpipe).
# Aufruf: tools/shot.sh <ausgabe.png> [weitere Spielargumente wie --map=tiber --zoom=0.5]
set -euo pipefail
out="$1"; shift
cd "$(dirname "$0")/.."
godot --headless --path . --import >/dev/null 2>&1 || true
xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --resolution 1600x900 --path . -- --screenshot="$out" "$@" 2>&1 | grep -v -E "^\s*$|ALSA|alsa|pulse" | tail -20
