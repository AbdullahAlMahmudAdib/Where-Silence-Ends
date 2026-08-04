#!/bin/bash
# 全量回归：所有 *_test.gd / *_check.gd / subtitle_smoke.gd，逐项超时保护
GD="/e/Godot_v4.7.1-stable_mono_win64/Godot_v4.7.1-stable_mono_win64_console.exe"
LOG="/tmp/regression_$(date +%s).log"
TESTS=$(ls tools/*_test.gd tools/*_check.gd tools/subtitle_smoke.gd 2>/dev/null | grep -v "\.uid$")
echo "共 $(echo "$TESTS" | wc -l) 项" >> "$LOG"
for t in $TESTS; do
  name=$(basename "$t" .gd)
  out=$(timeout 240 "$GD" --headless --path . --script "res://$t" 2>&1)
  if echo "$out" | grep -q "ALL PASS"; then
    echo "PASS  $name" >> "$LOG"
  elif echo "$out" | grep -qE "FAIL"; then
    echo "FAIL  $name" >> "$LOG"
    echo "$out" | grep -E "FAIL" | head -4 >> "$LOG"
  else
    echo "HANG? $name（无 PASS/FAIL 输出）" >> "$LOG"
    echo "$out" | tail -3 >> "$LOG"
  fi
done
echo "=== DONE ===" >> "$LOG"
echo "LOG=$LOG"
