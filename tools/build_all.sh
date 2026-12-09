#!/usr/bin/env bash
# Rebuilds every generated asset and the demo level from scratch.
#   1. Blender renders 3D models -> raw frames        (tools/blender/render_sprites.py)
#   2. Python turns them into pixel art + sheets       (tools/pipeline/postprocess.py)
#   3. Python generates ground tiles, UI, map layout   (tools/pipeline/make_world.py)
#   4. Godot imports assets and builds the scenes      (editor_tools/build_world.gd)
# Usage: tools/build_all.sh [only-this-sprite-name]
set -euo pipefail
cd "$(dirname "$0")"
BLENDER="${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"

echo "== 1/4 Blender render"
"$BLENDER" -b --factory-startup --python blender/render_sprites.py -- sprites_job.json ${1:-} 2>&1 | grep -E "DONE|Error|Traceback" || true
echo "== 2/4 Pixel-art post-process"
python3 pipeline/postprocess.py sprites_job.json
echo "== 3/4 Tiles, UI, map, placeholder audio"
python3 pipeline/make_beds.py
python3 pipeline/make_world.py
python3 pipeline/make_interiors.py
[ -f ../assets/music/.keep_mine ] || python3 pipeline/make_audio.py   # touch assets/music/.keep_mine to keep your own music
# Voices: no synthetic stand-ins any more (they sounded wrong). Put real recordings in assets/voice/
# under the names from pipeline/make_voices.py; the game plays whatever exists.
echo "== 4/4 Godot import + build scenes"
cd ..
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . res://editor_tools/build.tscn 2>&1 | grep -E "BUILD OK|entities|ERROR" | grep -v "leaked" || true
echo "Done. Run the game:  $GODOT --path $(pwd)"
