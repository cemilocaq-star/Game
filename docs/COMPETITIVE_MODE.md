# Competitive mode (round-based) - status

Branch `competitive-rounds`. Status words: IMPLEMENTED = code exists; VERIFIED = a passing test or real measurement; NOT VERIFIED = no test/measurement exists.

| Area | Status | Evidence |
| --- | --- | --- |
| Match rules: warm-up, 5 s freeze/buy, 105 s live, round end, half-time side swap, match end, economy (kill/loss/win rewards, loss streak), pistol round | IMPLEMENTED, VERIFIED | `tests/test_competitive_match.gd` (pure rules, absolute values, mutation-checked) |
| Server glue: rooms, team balance, buying, freeze lock, combat gating, late joiners | IMPLEMENTED, VERIFIED | `tests/test_competitive_room.gd` (real server logic) |
| Over the network (server + 2 clients, real UDP): freeze lock, buy, kill, round result with money, round 2 | IMPLEMENTED, VERIFIED | `tests/run_competitive_test.sh`, `tests/run_online_test.sh` |
| Client text/locks/buy button, menu entry, translations | IMPLEMENTED, VERIFIED (rules) | `tests/test_competitive_hud.gd`, `tests/test_menu_ui.gd` |
| Counter-strafe, continuous accuracy curve, fixed recoil pattern | IMPLEMENTED, VERIFIED | `tests/test_counter_strafe.gd` (mutation-checked), `test_movement_physics`, `test_weapon_feel`, `test_server_spread` |
| Round audio cues (go, win, lose, buy time, half-time) | IMPLEMENTED, VERIFIED (selection logic, synthesis) | `tests/test_competitive_hud.gd`, `tests/test_sfx_bank.gd`; how they sound is NOT VERIFIED (no ears here) |
| Funny soldier faces with expressions and blinking | IMPLEMENTED, VERIFIED | `tests/test_face_expression.gd` (mutation-checked) + render `tools/qa/capture_faces.gd` |
| Citadel lighting / materials | NOT CHANGED in this branch: the existing sun, shadows (HIGH/ULTRA), fog, glow and time-of-day presets were reviewed in renders | `tools/qa/capture_maps.gd`, `tools/qa/capture_quality.gd` |
| Render cost per quality tier (Citadel, software GL, 1280x720) | VERIFIED measurement | LOW/MEDIUM: 231-395 draw calls, 35k-63k primitives; HIGH/ULTRA: 668-1049 draw calls, 168k-248k primitives (shadow cascades) |
| Frame rate on a phone / PC GPU | NOT VERIFIED | no device or GPU in the build environment |
| Scene-level client UI test of the buy menu and HUD | NOT VERIFIED | only the pure rules are tested |
| More maps / more modes for competitive | NOT DONE | Citadel only |
