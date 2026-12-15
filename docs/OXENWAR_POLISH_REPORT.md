# OxenWar polish: match start, render cost, HUD

Branch `competitive-rounds`, four commits on top (plus this report) of `4ae41d5`:

| Commit | Subject |
| --- | --- |
| `2032cb9` | Start matches with loading, warm-up and a shared countdown |
| `e49e10c` | Draw and animate only what matters: merged map, occlusion, detail levels |
| `4ffda88` | Clear the fighting screen: slim HUD, prioritised notices, plant/defuse prompt |
| `51e50e7` | Stop repeating the round and countdown text |

`main` was not touched. Status words: IMPLEMENTED = in the code, VERIFIED = a test or a measurement ran and passed,
NOT VERIFIED = nothing here could check it (no real Android device).

**All numbers below come from a software renderer (Mesa llvmpipe under xvfb) on a 2-core cloud machine.
Draw calls, primitives, node counts and memory are properties of the scene and are meaningful as before/after
comparisons. Frame times from this machine are NOT device frame rates, and no real FPS was measured.**

## 1. Match start

Flow: loading screen (with progress, resource prewarm) -> room joined -> warm-up (movement, map, ready button; no score,
no round result) -> one server-authoritative 5 s countdown -> live. Late joiners get 8 s of protection and join the
current stage. A player that does not load within 15 s is not waited for. See `scripts/pre_match.gd`.

| Join flow (software renderer) | Before | After |
| --- | --- | --- |
| First frame on screen | 1444-1560 ms (frozen/blank) | ~100 ms (loading screen) |
| Room joined | 1958-2090 ms | ~1770 ms |
| Worst frame, whole run | 1096-1223 ms | 539-567 ms, behind the loading screen |
| Worst frame after the room is joined | not separated | 143-150 ms |
| Nodes | ~7550 | ~4480 |
| Static memory | 129-131 MB | 127 MB |
| Video memory | 71-73 MB | 85 MB (higher: prewarmed materials and merged meshes are resident before the first spawn) |

VERIFIED: `test_pre_match` (28), `test_pre_match_room` (43), `tests/run_prematch_test.sh` (two clients: countdown seen
0-1 ms apart, match start 0 ms apart), late join and ready/auto-start rules.

## 2. Rendering

IMPLEMENTED and VERIFIED by `test_static_world_batcher`, `test_render_detail`, `test_skeletal_avatar` and the
before/after counters:

* Static map meshes merged per (surface look, 48 m cell) with vertex colours: 3025 mesh nodes -> ~89 batches,
  collisions untouched.
* Occlusion culling from box occluders generated from the map's big solid walls; raycasts and server logic are not
  affected (test compares ray results with culling on and off).
* Remote players: skeletal avatar only (legacy procedural body is a fallback), animation rate by distance and by
  "behind the camera"; big-head event applies to the avatar.
* Phone profile: 2 shadow splits / 45 m, no glow, 0.9 render scale at MEDIUM (0.75 at LOW); crowd share by tier
  (LOW 50 %, MEDIUM 75 %); ox town clock hands and crowd shader parameters only update on change.
* Coplanar floor decals separated (z-fighting that the merge exposed).

Counters (draws / primitives; MEDIUM, desktop; software renderer):

| View | Before | After |
| --- | --- | --- |
| plaza | 369 / 153082 | 304 / 140554 |
| blue spawn | 589 / 205872 | 353 / 154878 |
| avenue west | 542 / 195026 | 358 / 159074 |
| south alley | 313 / 97076 | 208 / 76404 |
| facing wall | 222 / 50256 | 129 / 22428 |
| overview | 595 / 227979 | 359 / 168415 |

HIGH quality: plaza 1153 -> 661 draws, blue spawn 1313 -> 656. Phone profile MEDIUM: 395/615/567/339/248/621 ->
332/379/384/234/155/385 draws; phone HIGH plaza 1179 -> 479.

Occlusion on/off, same views: facing wall 157 -> 129 draws (37126 -> 22428 primitives), blue spawn 391 -> 353; the
images differ only by animation and timer.

Other: remote-player update 2194 -> 773 us/frame (10 players); building ten remote players 320 -> 196 ms;
nodes 8942 -> 4818; static memory 143.8 -> 123.5 MB; video memory 98.6 -> 89.3 MB.
Cost: scene start went 616 -> ~700 ms on desktop (the merge costs 75-110 ms of CPU; it runs behind the loading screen).

NOT VERIFIED: real device FPS / frame time, GPU time, thermal behaviour, whether occlusion culling is a net win on a
phone GPU/CPU, the 0.9 render scale on a real screen. The render-scale picture was only compared in the software
renderer.

## 3. HUD

Principle: the fighting screen shows health, stamina, the clock, score, the weapon and the one thing to do next.
Everything else is one tap away.

Removed from the screen (and why):

* Level/XP bar and "TEAM FREE" on the score plate: moved to the scoreboard line (`LEVEL n (xp/next) • FIREARMS … •
  GRENADE …`). Team shows only in team modes.
* Permanent "NEXT EVENT n" row: the clock grows a second line only while an event is running or during the warm-up.
* Weapon role line and weapon-mastery line on the weapon card (money stays in competitive).
* Killstreak label: streaks 3/5/7/10 already arrive as room announcements; other streaks use a short notice.
* Arsenal, Lobby (and Scores on PC) buttons: still exist as nodes (tests and key bindings use them) but are hidden;
  Scores / Arsenal / Lobby (and View on phone) are one row of shortcuts in the pause menu. PC keeps only Menu on
  screen, phone keeps Scores + Menu.
* Toasts: "SERVER VERIFIED", "MAP:" while the loading screen is up, duplicate time-of-day + round message, and the
  competitive phase toasts that repeated the line under the clock (only "GO!" stays).
* Countdown shown three times (clock line, caption, number): the clock now only says GET READY.

New: `scripts/ui/notice_center.gd` - priority queue (info / important / critical), two lines at most, same text
never twice, a critical message always gets a line, stale ones are dropped instead of showing late, held while the
loading screen, the countdown or the results own the screen. One line each, long text shrinks instead of wrapping.

Objective: a short line (`PLANT AT A OR B` / `DEFEND A AND B` / `CORE AT A • 23 SEC • DEFUSING 50%`); "PRESS F" and
the phone Use button appear only within reach of a site or the planted core.

**Bug found and fixed on the way (older than this work):** the phone's "Use" button pressed the `objective_interact`
action with `Input.action_press`, which raises no input event, so `_unhandled_input` never saw it and the server was
never asked to plant or defuse. It now calls the request directly. VERIFIED in `test_hud_overlap` with a fake
network (the request count goes to 1); not tried on a real phone.

Camera: `camera_feel.gd` has no random shake (only a bounded weapon kick and spawn FOV bump), so there was nothing to
reduce there. Stampede warning: lane marking + horn + hooves + a critical notice; no full-screen effect was added.

VERIFIED: `test_hud_overlap` (5490 checks: PC 1280x720 / 1600x720 / 1280x960 and phones at 4:3, 3:2, 16:9, 18:9,
19.5:9, 20:9, 21:9, each with and without a notch; no part overlaps another, nothing leaves the screen, the middle of
the view stays free in warm-up and in a live objective round, texts fit, notice rules, prompt/Use button, shortcuts),
`test_touch_layout` (2044), `test_ui_hud` (77), `test_hud_clock_layout`, `test_pause_menu_layout` (57),
`test_touch_buttons`, `test_touch_multitouch`, `test_touch_look`, `test_mobile_joystick`.

Not audited line by line: the start menu (`oxenwar_menu.gd`, 1648 lines). The in-match lobby panel has no duplicate
controls and was left as it is.

## 4. Cleanup

Checked every script and asset for references before touching anything. Nothing was unreferenced: soldier textures
are loaded by name (`soldier_builder.gd`), weapon icons by `"w_" + id`, the Rogue texture is referenced inside the
GLB. No asset was deleted. Code removed: the HUD fields and update paths listed above, the toast stack, the second
copy of the objective text logic, per-frame touch-button state work (now cached), and the crowd/clock per-frame
updates that did nothing between changes.

## 5. Tests run on the final tree

* `tools/qa/run_regression.py`: 92 tasks, every exit code 0, no SCRIPT ERROR. Engine ERROR lines at exit exist on the
  original commit too (mobile_joystick 6, weapon_skins 6, room_lifecycle 2, server_list 1, killcam 1) plus the
  expected `unknown peer ID` lines of `test_pre_match_room`.
* Online (real UDP, one server and clients): `run_online_test.sh` PASS 17, `run_competitive_test.sh` PASS 23,
  `run_stamina_online_test.sh` PASS 15, `run_abuse_test.sh` PASS, `run_open_server_test.sh` PASS,
  `run_prematch_test.sh` PASS, `run_reconnect_test.sh` PASS 9.
* `validate_project.py` PASS.
* Correction: the baseline reconnect test recorded at the start had not actually run (it needs the full godot path and
  an output directory); it was later run properly on the untouched commit and passed.

Not covered by an automated test and therefore NOT VERIFIED: a real Android device (touch feel, safe area on a real
notch, performance, thermals), a real GPU, long matches with many players, the look of every map at every time of day
after the HUD change (only the Citadel District was captured).

## 6. Compatibility

The server and the clients must be updated together: the pre-match flow adds two RPCs
(`_server_match_loaded`, `_server_match_ready`).

## 7. Evidence

`Evidence/polish/`: HUD before/after (phone and PC), render before/after, match-start contact sheets and two short
videos of the same competitive join (software renderer, 15 fps screen capture), render/join-flow logs, regression
summary, online test results.
