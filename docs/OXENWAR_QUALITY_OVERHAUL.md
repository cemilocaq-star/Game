# OxenWar — Gameplay Quality Overhaul (branch `competitive-rounds`)

Status labels are kept apart on purpose:
**IMPLEMENTED** = code is in the branch. **VERIFIED** = checked by an automated test or a measurement in this
session's cloud container (headless Godot 4.4.1, software GL). **NOT VERIFIED** = not checked, or only checkable on a
real phone. Nothing here was run on a real device, so nothing about phone feel, phone frame rate or touch comfort is
listed as VERIFIED.

## 1. Stamina / sprint (area 4)

### IMPLEMENTED
- `scripts/stamina_model.gd` (`StaminaModel`): one rule set shared by the local player and the server body.
  - 100 stamina, sprint drain 15/s (a full bar = 6.67 s of sprint), slide drain 5/s.
  - Regen 20/s after a 0.5 s pause; emptying the bar sets an **exhausted lock** with a 0.8 s pause and slower regen (12/s)
    until stamina reaches 40. While locked, sprint is impossible; the player walks at 6 m/s.
  - Sprint needs forward input (a sprint key alone does nothing).
- Server (`oxenwar_server_player.gd`) and client (`player.gd`) call the same model; the snapshot carries `stamina` and
  `exhausted`; the client applies them with `apply_server_stamina`. Session save/restore keeps the lock.
- Respawn resets the model. REVERSE_PANIC uses the player's own (un-flipped) intent.
- HUD: stamina bar shows the lock (red pulse) and a notch at the 40 mark.

### VERIFIED
- `tests/test_stamina.gd` (unit, real server body on a physics floor, game states, client/server parity over 9 s):
  walk 6, sprint 9, locked <= 6.3 m/s; BONK 11.7, NPC 7.02; freeze, death/respawn, slide; full-bar sprint 6.67 s; lock
  about 4.13 s; holding sprint for 60 s stays under 32 s of sprint. Worst stamina gap client vs server < 1.5.
  Mutation-checked (breaking the rule makes the test fail). It also reproduces the OLD rules to show what changed.
- `tests/run_stamina_online_test.sh`: a real UDP server and client on localhost, mutation-checked.
- Real-player recording `docs/qa/quality-overhaul/video/stamina_run.mp4` (software GL, 30 fps): 9 m/s sprint, stamina 0
  at about 6.6 s, 6 m/s with the key still held, unlock at 40, sprint resumes at 9 m/s.

### NOT VERIFIED
- Feel/balance on a real phone and under real latency (only localhost UDP was used).

## 2. HUD / health (area 3)

### IMPLEMENTED
- Score plate shrunk to 208x52 (trophy, score, team, level, thin XP bar).
- Vitals panel 236x104 -> 172x40: thick green health bar over a thin amber stamina bar; clearly different colour and
  thickness. On phones it sits under the score plate; on PC bottom-left, no longer overlapping the weapon card.

### VERIFIED
- Before/after screenshots in `docs/qa/quality-overhaul/hud/` (phone and PC, plus exhausted state).
- `test_ui_hud` (77 checks), `test_hud_clock_layout`, `test_ui_foundation`, `test_menu_phone_layout`, pause menu.

### NOT VERIFIED
- Readability and thumb reach on real phones of other sizes/notches (only the emulated phone viewport was captured).

## 3. Maps (area 2)

### IMPLEMENTED
- `tools/qa/measure_map_emptiness.gd`: headless 1 m distance field that lists the largest empty circles.
- Audit: the Citadel was already dense (1183 objects) but had six empty yards (largest empty circle 7.0 m).
- `scripts/maps/citadel/zones/ground_dressing_zone.gd` (mirrored on both sides): supply yard, planter court, wall nook,
  quiet corner — low cover (crates, barrels, carts, planter ring), trees, lamps, thin cobble/dirt/moss floor skins.
  A clear 3 m circle is kept in each yard. No bushes/rocks and a 48 m draw distance on round pieces to keep phone cost low.
  Solid pieces are built on server and client (collision parity); visual-only skins only on the client.

### VERIFIED
- Objects 1183 -> 1303; largest empty circle 7.0 m -> 6.2 m (the untouched team base); floor more than 6 m from any
  object: 0.0 %.
- `test_static_world_batcher` (caught and fixed a server/client collision mismatch), `test_map_flow`,
  `test_map_competitive`, `test_room_worlds` pass.
- Draw calls (software capture, NOT device FPS): LOW tier spawn view +13 (+3 %), corner view +26 (+11.5 %), mid view +1;
  HIGH corner +114 (+17 %).
- Before/after views: `docs/qa/quality-overhaul/maps/*_before_after.jpg` (before left, after right).

### NOT VERIFIED
- Real-device frame rate and memory. The corner view on LOW is +11.5 % draw calls; that is the number to watch on a phone.
- Other maps (non-Citadel) were not audited or changed. Team-base empty circles (±63.5, -0.5; 6.2 m) were left alone on purpose.
- Walkability was checked by the collision/flow tests and the clear-circle layout, not by a full navmesh sweep.

## 4. Animation conflicts (area 1, partial)

### IMPLEMENTED
- Audit found emotes kept playing during movement, shooting, reloading and hits. `EmoteCatalog.is_interrupted` is now
  the single rule (move > 0.2, airborne, sliding, jump/dash/slide pressed). The local player and the server body both
  apply it; firing, reloading, weapon switch, grenade and taking damage also end the emote.

### VERIFIED
- `tests/test_emote_interrupt.gd` (mutation-checked); CI runs it.

## 5. Not done (explicitly)
- **Character re-modelling** (proportions, clothing, materials): not attempted. Current soldiers are KayKit-skinned with
  six looks and faces; a re-model is risky without an art source and device checks.
- Camera/FOV transitions and other "fluid controls" tuning; mobile touch-button layout beyond moving the vitals panel.
- Other maps' decoration passes.
- Real-device testing of everything above.

## 6. Regression
- `tools/qa/run_regression.py`: 78 tasks, all exit code 0, no SCRIPT ERROR. A few tests print engine ERROR lines at
  exit (renderer leak notices; `"sprint" InputMap action` in `test_mobile_joystick`, RPC unknown peer in
  `test_room_lifecycle`, a deliberate bad-JSON case in `test_server_list`). These were checked against the previous
  commit (`df44787`) and are the same there: pre-existing, not caused by this work.
- CI (`.github/workflows/godot-ci.yml`) now also runs the stamina, online stamina and emote-interrupt tests.
