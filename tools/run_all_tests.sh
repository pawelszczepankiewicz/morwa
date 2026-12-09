#!/usr/bin/env bash
# Runs every logic test scenario and prints a summary (OK / FAIL / script errors).
# Usage: tools/run_all_tests.sh            (about 10 minutes)
cd "$(dirname "$0")/.."
TESTS="selftest savetest explore livetest schedule tidetest baytest doortest heisttest guardtest defensetest reacttest
ecotest crafttest misttest maptest chaptertest factiontest signtest trespasstest voicetest pigeontest ch3test ch4test ch5test ch6test menutest padtest reachtest piertest stucktest hudtest introtest quicktest bartest bedtest crabtest steptest seweryntest fighttest twisttest"
LOG=tools/build/all_tests.log
: > "$LOG"
for t in $TESTS; do
  out=$(tools/run_test.sh "$t" 180)
  ok=$(grep -c "OK " <<< "$out" || true)
  fail=$(grep -c "FAIL" <<< "$out" || true)
  err=$(grep -cE "SCRIPT ERROR|Parse Error" <<< "$out" || true)
  printf "%-14s OK %3d  FAIL %d  ERR %d\n" "$t" "$ok" "$fail" "$err"
  echo "== $t" >> "$LOG"; echo "$out" >> "$LOG"
done
echo "--"
echo "total OK $(grep -c 'OK ' "$LOG"), FAIL $(grep -c 'FAIL' "$LOG"), ERR $(grep -cE 'SCRIPT ERROR|Parse Error' "$LOG")   (log: $LOG)"
