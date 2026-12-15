# Sübut indeksi

Hər sətir: fayl, nəyi sübut edir, hansı əmrlə yaranıb, doğrulama səviyyəsi. Bütün sübut real build-dən (software GL) gəlir; montaj yoxdur.

| Fayl | Nəyi sübut edir | Əmr | Səviyyə |
|---|---|---|---|
| `baseline/regression_results.json`, `baseline/logs/` | 91/92 mövcud yoxlama keçir (1-i PATH problemi) | `python3 tools/qa/run_regression.py --godot <godot> --output <dir>` | VERIFIED-AUTO |
| `baseline/invariants.json` | rig/klip/face/collision/şəbəkə baseline hash-ləri | `python3 tools/verify_invariants/verify_invariants.py --godot <godot> --update` | VERIFIED-AUTO |
| `baseline/perf/render_{desktop,phone}.txt` | əvvəlki draw call / primitive / yaddaş sayğacları | `tools/qa/measure_match_render.gd` (xvfb, software GL) | VERIFIED-AUTO (sayğac; kadr tezliyi deyil) |
