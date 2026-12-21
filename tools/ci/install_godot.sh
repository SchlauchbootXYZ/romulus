#!/usr/bin/env bash
# Installiert die Godot-Version des Projekts (Linux, x86_64) für CI-Läufe.
set -euo pipefail
release="${GODOT_RELEASE:-4.8-stable}"
dest="${GODOT_DIR:-$HOME/.godot-bin}"
mkdir -p "$dest"
curl -fsSL -o "$dest/godot.zip" \
  "https://github.com/godotengine/godot/releases/download/${release}/Godot_v${release}_linux.x86_64.zip"
unzip -o -q "$dest/godot.zip" -d "$dest"
mv -f "$dest/Godot_v${release}_linux.x86_64" "$dest/godot"
chmod +x "$dest/godot"
rm -f "$dest/godot.zip"
if [[ -n "${GITHUB_PATH:-}" ]]; then
  echo "$dest" >> "$GITHUB_PATH"
fi
"$dest/godot" --version
