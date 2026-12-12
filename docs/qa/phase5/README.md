# Phase 5 — texture quality, camera / FOV, touch layout (branch `competitive-rounds`)

Builds on commit `3dd36ea` (skinned PBR soldier meshes). `main` was not touched.

Labels: **IMPLEMENTED** = in this branch's code or assets. **VERIFIED** = a test or measurement run in the cloud
container (headless Godot 4.4.1, software GL under xvfb) passed. **NOT VERIFIED** = no real evidence. **NOT FIXED** = known
defect that is still there. Nothing here was run on an Android device, so nothing about device feel, frame time, GPU
memory or touch comfort is VERIFIED.

## 1. Characters: texture stripes, material quality, VRAM compression

**IMPLEMENTED**
- Cause of the horizontal stripes on tubes: (a) the trim textures were one-direction ribbing (`rib`/`knit`) and (b) every tube was
  stretched over a whole texture cell whatever its size. Now: UVs are metric (`TILE = 0.45 m` of surface per texture cell, extra rings
  at tile boundaries, planar cap UVs; `scripts/soldier_mesh_kit.gd`), every cell is one seamless period plus a wrapped gutter
  (`scripts/soldier_textures.gd`), trims use a `strap` pattern, pattern frequency is higher and contrast lower.
- Materials: albedo 512, normal (strength 2.6) and a packed roughness / metallic / AO map (256); anisotropic mip filtering
  (`scripts/soldier_builder.gd`).
- Boots rebuilt (ankle shaft, shoe tube, sole tube; no detached slab), thighs narrower at the top, scout cap bill raised off the eyes,
  team stripes follow the torso curve (`_chest_band`), all in `scripts/soldier_looks.gd`.
- VRAM compression: the 18 textures are imported with `compress/mode = VRAM`, mipmaps on, normal-map mode for the normal maps. The
  `.import` files are committed (`.gitignore` exception). `project.godot` enables `import_s3tc_bptc` (desktop); `import_etc2_astc`
  (Android) was already on. Measured size of the imported `.ctex` files for one look (operator): albedo 174,828 B + normal 349,604 B +
  rm 43,756 B = about 555 KB, for 4x the texels of the old 256 px set. The same set uncompressed at 512 would be about 3 MB per look.
- Mesh budget: operator 6048 triangles / 4682 vertices (limits 6500 / 5000).

**VERIFIED**: `tests/test_soldier_meshes.gd` PASS (geometry, distinct bodies, gear clear of the body, skin stability, visible faces, PBR
textures, textures are VRAM-compressed and have mipmaps). Log: `tests/test_soldier_meshes.log`.

**Evidence**: `characters/compare_<look>_sheet.jpg` (front / back / side / three-quarter / face / gameplay view) and
`characters/compare_<look>_closeups.jpg` (head, chest, back, boots). Top is the render of `3dd36ea`, bottom is this branch, same
light and camera for all six looks (`tools/qa/render_character_closeups.gd`, plus the existing sheet renderer).

**NOT FIXED**
- Fine converging stripes where a pattern meets the pole of a dome (operator helmet top, scout cap top).
- A possible UV seam on very narrow tubes; not confirmed visible, not tested.
- Compression was imported for desktop formats here. ETC2 / ASTC import and the real size / look on Android: **NOT VERIFIED**.

## 2. Face expressions in gameplay states

**VERIFIED** (all run, all exit 0)
- `tests/test_face_expression.gd`, `tests/test_face_sync.gd` PASS (six looks and a late joiner show identical faces for the same snapshot
  stream; run, jump, land, fall, hurt, focus, dead, respawn, cheer, sad in order).
- `tools/qa/capture_faces.gd`: every expression differs from every other on every look. Closest pair per look is 0.058 or more
  (threshold 0.02); closest pair across looks for one expression is 0.117 or more (threshold 0.01). `faces/capture_faces_check.log`.
- `tools/qa/capture_gameplay_faces.gd` (real Citadel scene, soldiers driven by `main.gd`'s network handlers): faces have detail on 6/6
  soldiers at 3 / 6 / 12 / 25 m and have no face detail at 45 / 70 / 85 m (0/6, the distance LOD). `faces/gameplay_states_contact.jpg`
  (rows run, hurt, focus, cheer, fall; columns the six looks), `faces/faces_sheet.jpg`.
- Faces still sit correctly with the new head gear (scout cap bill no longer cuts across the eyes).
- Face cost (`tools/qa/measure_faces.gd`, software renderer, so only relative): 48.6 µs per frame for 10 soldiers with every-frame
  apply, 183 µs with LOD at 30 m, 3 µs when hidden beyond 70 m. `faces/measure_faces.log`.

**Notes**: the gameplay capture has no still for the "dead" expression (the tool's state list does not include it); the dead face is
covered by the sheet and the two tests. The capture log shows `Infinite loop detected` errors from looping tweens in `main.gd` /
`oxenwar_event_fx.gd` whose targets are freed while the capture tears down; this branch does not change those files, but the baseline
was not re-run with this capture tool, so "pre-existing" is **NOT VERIFIED**.

## 3. Camera and FOV

**IMPLEMENTED** (`scripts/camera_feel.gd`, `scripts/player.gd`)
- Sprint kick FOV is held while airborne (up to 1 s) instead of dropping during a sprint jump; slower FOV speed during the landing settle.
- Eye height follows a critically damped spring (`HEIGHT_OMEGA = 20`), so slide in/out and landings have no velocity jump.
- Death no longer snaps the FOV (`begin_death()`); respawn eases in with a small FOV bump and eye drop (`begin_respawn()`, bump scaled
  down while aiming, no landing dip). `reset()` (hard cut) is no longer used by the game.

**VERIFIED**
- `tests/test_camera_feel.gd` PASS, 60 checks (continuity for walk / sprint / jump / long fall / death while sprinting and while aiming /
  respawn at 30, 60 and 144 fps; spring starts at rest, no overshoot, peak under 4.2 m/s).
- `tools/qa/bench_camera_feel.gd`: 1.24 µs per `step`, 0.0074 % of a 16.7 ms frame (cloud CPU).
- Real run recorded twice (before and after, practice mode, Citadel, 960x540, fixed 30 fps, 630 frames each):

| Situation | before | after |
|---|---|---|
| sprinting jump, FOV | 86.34 .. 90.42, 19.1 deg/s | 90.49 .. 90.50, 0 deg/s |
| dying while sprinting | 134.9 deg/s snap | 14.9 deg/s |
| slide, eye | 4.95 m/s | 3.60 m/s |
| respawn | no cue | gentle bump, 13.9 deg/s |

Full table: `camera/camera_rates.md`. Chart: `camera/camera_fov_eye.png`. Traces: `camera/camera_trace_before.csv`,
`camera/camera_trace_after.csv`. **Video proof**: `camera/camera_before_after.mp4` (1920x540, before on the left, after on the right, timeline
labels). Re-create with `tools/qa/record_camera_run.gd` and `tools/qa/analyze_camera_trace.py`.

**Not changed on purpose**: aim-down-sights zoom is still 147.5 deg/s (18 deg in about 0.12 s, snappy by design); the first-person /
external view switch is still a hard cut.
**NOT VERIFIED**: how it feels on a phone, at real frame rates, or with real touch input; the video comes from a software renderer.

## 4. Touch layout and multi-touch

**What was wrong with the tools (fixed, IMPLEMENTED)**
- `tools/qa/capture_phone_hud.gd` never applied the touch profile, so its "phone" picture was the PC layout. It now builds the real touch
  layout (shared probe) at a chosen aspect ratio (`OXENWAR_ASPECT`).
- Both capture tools left the start menu / lobby panel open over the HUD; they now hide it so the picture shows a match.
- `tools/qa/touch_layout_probe.gd` assumed 720 logical px of height for every ratio. The project uses `canvas_items` + `expand`, so a screen
  narrower than 16:9 keeps 1280 px of width and gains height. The probe now follows that rule. (With the wrong rule, 4:3 and 3:2 showed 10
  and 5 overlaps; with the right one they show 0. Those were probe errors, not layout errors.)
- `tools/qa/audit_touch_layout.gd` counted the grenade chip inside the weapon card as an overlap (it is a child of the card by design). It is
  now an explicit exception, and the audit covers 4:3, 3:2, 16:9, 18:9, 19.5:9, 20:9 and 21:9 (`OXENWAR_RATIOS` filters them).

**Layout change (IMPLEMENTED, `scripts/ui/game_hud.gd`)**: the strict test found the phone weapon card only 8.4 units from Slide (16:9,
4:3, 3:2) and 3.4 units from Reload and 8.2 from the joystick with a notch inset. The card is now 282 wide (was 300), sits 8 above the bottom
edge (was 12) and has tighter inner padding. It was also clipping "MAGNUM REVOLVER" and "POINT BLANK, DEVASTATING"; every weapon name and
role now fits. Joystick, camera area and the six action buttons were already clear of each other and the edges, so they are unchanged.
The card is `MOUSE_FILTER_IGNORE`, so a camera drag that starts on it still turns the view.

**VERIFIED**
- `tests/test_touch_layout.gd` PASS, 2184 checks on 7 aspect ratios, each with and without a 24 px notch inset: everything on screen, 20 px from
  the edges, at least 12 px between touch controls and at least 12 px from the weapon card, no overlap with the HUD, 52 px minimum target,
  joystick in the left third, Fire in the right half, buttons cover under 20 % of the look area, health/stamina panel still 172x40, every weapon
  name and role fits the card.
- `test_touch_buttons` (33), `test_touch_look` (13), `test_touch_multitouch` (two fingers press two buttons together, only the owner finger
  releases a held button, emulated mouse events are swallowed, stick edge sprints, double-tap Jump dashes), `test_mobile_joystick`: PASS.
- Audit: 0 overlaps and 12 px minimum gap on all 7 ratios, after the change (`mobile/audit_after.log`; before: `mobile/audit_before.log`).
- Pictures: `mobile/compare_touch_<ratio>.jpg` (before left, after right), `mobile/compare_hud_phone*.jpg`, `mobile/after_states_19.5x9.jpg` (Fire held,
  too little stamina for Slide and Jump).

**NOT VERIFIED**: touches from real fingers on a real Android screen (the tests inject events), thumb reach and comfort, notches or cutouts
other than the simulated 24 px inset, gesture-bar conflicts, tablets in split-screen, any frame-rate effect.

## 5. Regression

- `python3 tools/qa/run_regression.py --output <scratch dir>`: 84 tests, all exit 0, no script errors (`tests/regression_results.json`). The baseline
  on `3dd36ea` (`tests/baseline_3dd36ea_results.json`) had the same 84 results; the same five tests report the same engine error counts in both
  runs (`test_mobile_joystick` 6, `test_weapon_skins` 6, `test_room_lifecycle` 2, `test_server_list` 1, `test_vote_panel` 1), so nothing new was added.
- Online tests with real UDP sockets on localhost, all PASS (`tests/online_tests_summary.txt`): online, competitive, open server, abuse, reconnect, stamina.
  (The abuse and reconnect scripts need `<godot> <output dir>` arguments; the first attempt without them was a wrong invocation, not a test failure.)
- Temporary results were written outside the repository; no `qa/results` folder is committed.

## 6. Not done / open

- Real Android device test of any of the above: NOT VERIFIED.
- Dome-pole texture pinch: NOT FIXED.
- Aim-down-sights FOV rate and the view-toggle cut: unchanged.
