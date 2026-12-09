#!/usr/bin/env bash
# Run one in-game test scenario with a watchdog (kills the game if it hangs).
# Usage: tools/run_test.sh <scenario> [seconds]
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
FLAGS=()
case "$1" in play_*|duels) FLAGS=(--headless --fixed-fps 60) ;; esac      # the robot plays as fast as the computer can
perl -e 'alarm shift; exec @ARGV' "${2:-90}" "$GODOT" ${FLAGS[@]+"${FLAGS[@]}"} --path . -- --capture="tools/build/test_$1.png" --scenario="$1" 2>&1 \
  | grep -E "TEST|EXPLORE|SCHEDULE|HEIST|GUARD|DEFENSE|REACT|ECO|CRAFT|MIST|MAP|CHAPTER|FACTION|SIGNS|TRESPASS|VOICE|PIGEON|CH3|CH4|CH5|CH6|MENU|PAD|REACH|HUD|INTRO|SAVE|BAR|BED|CRAB|STEP|PLAY|FIGHT|SCRIPT ERROR|Parse Error|at: res"
