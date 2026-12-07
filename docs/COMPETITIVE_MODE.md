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
| Faces in gameplay: run, jump, long fall, landing wince, hurt (also for the local player's third-person body), shooting focus, knocked out, respawn surprise, round win/loss, blinks and glances while moving | IMPLEMENTED, VERIFIED (rules and avatar triggers) | `tests/test_face_expression.gd` (state precedence, hysteresis, per-trigger checks, mutation-checked) |
| Faces over the network: same snapshot stream gives the same face on six looks and a late joiner; the round's story (run, jump, land, fall, hurt, focus, dead, respawn, cheer, sad) plays in order; blinks continue | IMPLEMENTED, VERIFIED (real `OxenWarRemotePlayer`, real clock, 20 Hz snapshots, same calls as `main._on_remote_player_state`; mutation-checked) | `tests/test_face_sync.gd`. Not part of it: the UDP transport (the faces use no extra network message, only state that the server already sends) |
| Face level of detail and update cost | IMPLEMENTED, VERIFIED measurement (this machine only) | `tools/qa/measure_faces.gd`: 10 soldiers, face rig CPU per frame: 456-566 us (update + apply every frame) -> 287-311 us (skip when settled) -> 139 us at 30 m (20 Hz) -> 78 us at 60 m (8 Hz) -> 3 us beyond 70 m (hidden; 42 m on LOW quality). Renderer: faces add about 10 draw calls and 2.3k primitives per soldier while drawn (475 vs 377 objects for 10 soldiers) |
| Faces in the real Citadel scene (close-ups per state and look, 3-85 m series, short video) | IMPLEMENTED, VERIFIED by looking at renders (software GL, virtual clock) | `tools/qa/capture_gameplay_faces.gd`; 45 m and beyond is rendered on a flat floor in the same world (the city has no straight street that long) |
| Face cost on a phone (CPU ms, draw-call budget, thermal) | NOT VERIFIED | no device here; numbers above are a cloud CPU with a software renderer |
| Citadel lighting / materials | NOT CHANGED in this branch: the existing sun, shadows (HIGH/ULTRA), fog, glow and time-of-day presets were reviewed in renders | `tools/qa/capture_maps.gd`, `tools/qa/capture_quality.gd` |
| Render cost per quality tier (Citadel, software GL, 1280x720) | VERIFIED measurement | LOW/MEDIUM: 231-395 draw calls, 35k-63k primitives; HIGH/ULTRA: 668-1049 draw calls, 168k-248k primitives (shadow cascades) |
| Frame rate on a phone / PC GPU | NOT VERIFIED | no device or GPU in the build environment |
| Scene-level client UI test of the buy menu and HUD | NOT VERIFIED | only the pure rules are tested |
| More maps / more modes for competitive | NOT DONE | Citadel only |
