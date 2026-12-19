#!/usr/bin/env bash
# Per-tier render measurement: one match launch per tier and profile (map-time choices follow the tier), then comparison to a baseline.
# usage: tools/qa/measure_tiers.sh <godot> <out_dir> [baseline_dir]   (baseline_dir holds baseline_*_desktop.txt / _phone.txt)
set -u
GODOT=${1:?godot}; OUT=${2:?out}; BASE=${3:-Evidence/overhaul/ip5-trim}
mkdir -p "$OUT"
for p in desktop phone; do
  extra=""; [ $p = phone ] && extra="OXENWAR_FORCE_TOUCH=1"
  : > "$OUT/new_$p.txt"
  for t in LOW MEDIUM HIGH; do
    timeout 500 xvfb-run -a -s "-screen 0 1400x800x24" env LIBGL_ALWAYS_SOFTWARE=1 $extra OXENWAR_MEASURE_TIER=$t OXENWAR_CAPTURE_DIR="$OUT/img_$p" \
      "$GODOT" --path . --rendering-driver opengl3 --script tools/qa/measure_match_render.gd 2>&1 | grep -E "^RENDER $p $t " >> "$OUT/new_$p.txt"
  done
  python3 tools/qa/compare_render.py "$BASE/baseline_d705aae_$p.txt" "$OUT/new_$p.txt" --profile $p > "$OUT/compare_$p.txt"
  grep WORST "$OUT/compare_$p.txt"
done
