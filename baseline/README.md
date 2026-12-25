# Baseline (before the visual overhaul)

Commit: `471a20a` on `competitive-rounds` (local tag `pre-visual-overhaul`). Working tree was clean, so no snapshot commit was needed.
Engine: Godot 4.4.1 stable (official Linux x86_64 build), headless, run in the cloud workspace (no GPU, no Android device).

| File | What it is | How it was made |
|---|---|---|
| `regression_results.json`, `logs/*.log` | all 92 existing checks (4 structural, import, 86 Godot tests, live proxy) | `python3 tools/qa/run_regression.py --godot <godot> --output <dir>` |
| `invariants.json` | skeleton / rest pose / clips per look, face + emote names, Citadel collision hashes (full + base), spawn and bomb-site points, network RPC schema | `python3 tools/verify_invariants/verify_invariants.py --godot <godot> --update` |
| `perf/render_desktop.txt`, `perf/render_phone.txt` | draw calls / primitives / objects per quality tier and view, node count, static and video memory | `tools/qa/measure_match_render.gd` under `xvfb-run` with `LIBGL_ALWAYS_SOFTWARE=1` (phone: `OXENWAR_FORCE_TOUCH=1`) |

## Result: 91 of 92 pass, 1 environment failure
* `live_proxy` exited 1 in the bulk run only because `godot` was not on `PATH` (`FileNotFoundError`). With Godot on `PATH`
  it passes: `logs/live_proxy_retry_with_godot_on_path.log`.
* Six tests exit 0 but print engine `ERROR:` lines. They exist before any overhaul change and were NOT "fixed":
  * `test_mobile_joystick` (6): headless InputMap has no `sprint` action when the script releases it.
  * `test_pre_match_room` (3), `test_room_lifecycle` (2): RPC to a peer that just disconnected (the test disconnects on purpose).
  * `test_server_list` (1): deliberate malformed JSON input.
  * `test_vote_panel` (1), `test_weapon_skins` (6): dummy-renderer RIDs leaked at exit.
* The slowest tests: `test_map_flow` 33 s, `test_stamina` 23 s, `test_map_competitive` 20 s.

## What the numbers are
Software-GL counters (draw calls, primitives) are meaningful for relative comparison. They are not frame times and not
Android results: device FPS, temperature and APK size are NOT VERIFIED (see `docs/overhaul/ANDROID_DEVICE_CHECKLIST.md`).
