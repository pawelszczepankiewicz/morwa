#!/usr/bin/env bash
# Builds the beta packages for testers: macOS (.zip with Morwa.app), Windows (.exe) and Linux, into build/beta/.
# Needs Godot's export templates (free, ~1 GB, once): Godot editor → Editor → Manage Export Templates → Download and Install.
# Usage: tools/export_beta.sh [macOS|Windows|Linux]   (no argument = all three)
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
VER=$("$GODOT" --version | sed -E 's/^([0-9.]+)\.([a-z]+)\..*/\1.\2/')
TPL="$HOME/Library/Application Support/Godot/export_templates/$VER"
if [ ! -d "$TPL" ]; then
  echo "Brak szablonów eksportu Godota ($VER)."
  echo "Otwórz Godota: Editor → Manage Export Templates → Download and Install, potem uruchom ten skrypt ponownie."
  exit 1
fi
mkdir -p build/beta/Morwa-Windows build/beta/Morwa-Linux
for p in ${1:-macOS Windows Linux}; do
  echo "== $p"
  "$GODOT" --headless --path . --export-release "$p" 2>&1 | grep -vE "^\s*$|leaked" | tail -3 || true
done
cp docs/BETA.md build/beta/CZYTAJ_MNIE.md
( cd build/beta && [ -d Morwa-Windows ] && zip -qr Morwa-Windows.zip Morwa-Windows || true )
( cd build/beta && [ -d Morwa-Linux ] && zip -qr Morwa-Linux.zip Morwa-Linux || true )
ls -lh build/beta
