#!/usr/bin/env bash
# Misst Bildzeit, Zeichenaufrufe und Grafikspeicher einer großen Stadt, je Zoomstufe eine Zeile.
# Aufruf: tools/bench.sh [weitere Spielargumente wie --hour=21 oder --quality=low]
# Mit Bildschirm auf der echten Grafikkarte, sonst mit Xvfb und Mesa (llvmpipe).
set -euo pipefail
cd "$(dirname "$0")/.."
run=(godot --rendering-driver opengl3 --resolution "${SIZE:-1600x900}" --path . -- --scene=game --map=campania --demo=5 --rich --months=18 --hour=10 --bench=${FRAMES:-10} "$@")
[[ -n "${DISPLAY:-}" ]] || run=(xvfb-run -a -s "-screen 0 2560x1440x24" "${run[@]}")
"${run[@]}" 2>&1 | grep -E "^(Zoom|Knoten|SCRIPT ERROR)"
