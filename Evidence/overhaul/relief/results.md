# Relief (real brick / ashlar / paving) — results

* `tests/test_relief_visuals.gd`: PASS (faces scanned, range 0 builds nothing, cells built near camera, no collision/light/shadow, bigger range builds more, far camera frees every cell, texture/unit alignment for brick, stone, cobble).
* `tools/map_audit/map_audit.py --check`: collision + LOS fingerprints unchanged.
* Full regression: 109 checks, none failing, no new engine errors.
* Render budget: see `render_summary.txt` (sum of six views, software GL, relative).
