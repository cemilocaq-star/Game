# OxenWar — Character, Camera & Mobile UX Overhaul (branch `competitive-rounds`)

Status labels are kept apart: **IMPLEMENTED** = in the code/assets of this branch. **VERIFIED** = checked by a test
or measurement run in the cloud container (headless Godot 4.4.1 and software GL). **NOT VERIFIED** = no sufficient
evidence. Nothing was run on a real phone, so no statement about device feel, frame rate or touch comfort is VERIFIED.
`main` was not touched.

## Phase 1 — Audit (baseline, before any change)

| Area | Finding | Evidence |
|---|---|---|
| Characters | Six soldier looks on the KayKit rig, but the torso was two flat boxes, no shoulder line, small head: all six had nearly the same silhouette. Face system (11 expressions, blink, gaze, quirks, LOD) is already complete. | `docs/qa/quality-overhaul/characters/before_*.png` |
| Camera | FOV was set in one line from the aim blend only (86 → 68). No sprint/slide/landing feedback. Eye height was written in three places (a per-frame `move_toward`, a direct set on server slide, a reset when leaving the external view); the server slide teleported the eye 0.5 m. Nothing reset on respawn. | `scripts/player.gd` (git history) |
| Mobile | Joystick 2 px from the bottom edge (its 164 px minimum size was larger than the 146 px slot). Kill feed (4 rows) overlapped the Jump button. Touch controls only 8 px apart, 16 px from the right edge. A narrow-screen HUD callback also moved the kill feed back under the buttons (two owners). One stray touch-drag event had no limit on how far it could turn the view. | `docs/qa/quality-overhaul/mobile/before_*.png`, `tools/qa/audit_touch_layout.gd` |

## Phase 2 — Characters

### IMPLEMENTED
- `scripts/soldier_builder.gd`: tapered, rounded torso (ten-sided frustums for waist, chest, vest; wide shoulders, narrow
  waist) instead of flat boxes; a bigger comic head per look (1.20–1.38×, applied to the whole head attachment so headgear,
  face parts and headset scale together and the face rig keeps working); a per-look body width (`bulk` 0.88–1.14) so the six
  silhouettes differ: scout lean, sentinel and operator broad, vanguard and ghost slimmer.
- Same part names, materials and counts, so animations, weapon mounts, face rig and team recolouring are untouched.

### VERIFIED
- `tests/test_soldier_silhouettes.gd` (79 checks, mutation-checked): head scale range, every look has its own head/body
  proportions, torso is tapered cylinders with shoulders wider than the waist, face parts are under the scaled head,
  budget per look (<= 52 parts, <= 22 materials against limits of 120 and 40).
- Existing `test_face_expression`, `test_face_sync`, `test_skeletal_avatar`, `test_character_motion_rig`,
  `test_third_person_view`: PASS.
- Renders: `docs/qa/quality-overhaul/characters/` (idle, run, side; `before_after_crop.png` is before on top, after below).

### NOT VERIFIED / NOT DONE
- A full re-model with new meshes or textures was **not** done: the bodies are still primitives pinned to the KayKit
  rig. This pass changes proportions and silhouettes, it does not make them "finished art".
- Face expressions, LOD and blink were reviewed and left as they were (already covered by tests); no new expressions were added.
- No new idle/jump/landing body clips were authored (the clips are the rig's own). Landing and slide transitions were
  improved on the camera side only.
- Looks at game distance on a phone screen were not reviewed on a device.

## Phase 3 — Camera and FOV

### IMPLEMENTED
- `scripts/camera_feel.gd` (`CameraFeel`): the single owner of the first-person FOV and eye height.
  - FOV = aim blend (86 → 68) + speed kick × (1 − aim). Sprint kick +4.5° (from 6.5 m/s up to full at 8.8 m/s),
    slide +3° (a slide replaces the sprint kick, they never add), aiming removes the kick.
  - Hard limits 64–94°, FOV slew limit 160°/s, every blend uses `1 − exp(−rate·dt)` (frame-rate independent), frame
    time clamped to 0.25 s.
  - Eye height eases between stand 1.55 m and slide 1.05 m; a hard landing dips the eye by at most 0.08 m, built up over a few frames and recovered in about 0.4 s.
  - `reset()` on death and respawn.
- `scripts/player.gd`: `_process` is the only place that writes `camera.fov` and (in first person) `camera.position.y`;
  the per-frame height code and the direct set in `apply_server_slide` were removed. Only the local player has a camera,
  and nothing was added to the network or the server.
- `scripts/look_control.gd`: one touch-drag event can turn the view by at most 0.3 rad (a stray huge delta no longer snaps the camera).

### VERIFIED
- `tests/test_camera_feel.gd` (33 checks, mutation-checked twice): rest/sprint/walk/ADS/slide FOV values, limits under
  absurd input, no frame exceeds the slew limit, monotonic return without undershoot, same FOV at 30/60/90/144/240 fps (spread
  < 0.2°), same slide height at 30–144 fps, 5 s hitch clamp, soft landing no dip, hard landing dip <= 0.08 m and not in one
  frame, reset; real player: slide does not teleport the eye, death/respawn reset.
- Real-player recording in the Citadel: `docs/qa/quality-overhaul/video/camera_run.mp4`, frame data in
  `docs/qa/quality-overhaul/camera/camera_trace.csv` (30 fps): idle 86.00°, sprint 90.50°, back to 86.00° after the sprint,
  slide 88.8° with the eye at 1.05 m, ADS 68.00°. Largest FOV change per frame outside ADS: 0.61° (the ADS zoom itself, which is
  the existing weapon animation, moves up to 4.9° per frame at 30 fps).
- Cost: `tools/qa/bench_camera_feel.gd`: 0.92 µs per call headless (0.0055 % of a 60 fps frame; a desktop CPU, not a phone).

### NOT VERIFIED
- How it feels on a phone, and on real motion sickness thresholds (kick values are conservative, not user-tested).
- Camera clipping against the body/walls was not changed and not re-measured; third-person view tests pass.
- Gyro and PC mouse look were not changed.

## Phase 4 — Mobile UX

### IMPLEMENTED
- Constants in `scripts/ui/game_hud.gd`: `TOUCH_EDGE` 20 px, `TOUCH_GAP` 12 px (was 8), joystick never smaller than its own
  164 px (bottom margin 2 → 20 px), kill feed shown with 3 rows on phones and placed only by the HUD builder (one owner;
  the narrow-screen callback keeps it clear of the clock).
- The 172×40 health/stamina panel is unchanged. Six action buttons, double-tap Jump = dash, stick edge = sprint stay as they were.

### VERIFIED
- `tests/test_touch_layout.gd` (896 checks, mutation-checked twice) on 16:9, 18:9, 19.5:9, 20:9, each also with a 24 px side
  inset (notch): every touch control on screen, >= 20 px from the edge, >= 12 px from each other, no overlap with the HUD, targets
  >= 52 logical px, vitals panel still 172×40, joystick in the left third, Fire in the right half, buttons cover < 20 % of the look area.
- `tests/test_touch_look.gd` (13 checks): joystick and look finger at the same time, a second finger is ignored while the
  first owns the look, release of the joystick leaves the look alone, a drag over the joystick area does not turn the view, a 4000 px
  stray drag turns at most 0.3 rad. `test_touch_multitouch`, `test_mobile_joystick`, `test_look_control` PASS.
- Screenshots `docs/qa/quality-overhaul/mobile/before_*.png` / `after_*.png` (the menu login overlay visible behind the HUD is
  a harness artifact of the offline capture, not part of the HUD).

### NOT VERIFIED
- Real multi-touch on a device (the tests send synthetic events), real notch / gesture-bar insets, thumb reach on different hands and phone sizes, and button transparency over real gameplay.
- Active/passive visual states and icon style were not redesigned.

## Phase 5/6 — Integration and regression

| Test | Result | Evidence |
|---|---|---|
| Character tests | PASS | `test_soldier_silhouettes`, `test_face_expression`, `test_face_sync`, `test_skeletal_avatar`, `test_character_motion_rig`: exit 0, no script errors |
| Camera tests | PASS | `test_camera_feel` 33 checks, `test_third_person_view`, `test_weapon_view_integration`, `test_weapon_viewmodel_anim` |
| Mobile UI tests | PASS | `test_touch_layout` 896 checks, `test_touch_look` 13, `test_touch_multitouch`, `test_mobile_joystick`, `test_ui_hud`, `test_menu_phone_layout` |
| Multiplayer regression | PASS | all six online scripts (`run_online`, `run_competitive`, `run_open_server`, `run_abuse`, `run_reconnect`, `run_stamina_online`) exit 0 |
| Stamina | PASS | `test_stamina` (unchanged rules) |
| Full regression | PASS with known noise | `tools/qa/run_regression.py`: 82 tasks, every exit code 0, no SCRIPT ERROR. The runner's own exit code is 1 because 5 tests print engine ERROR lines at exit (renderer leak notices, `"sprint" InputMap action`, `unknown peer`, a deliberate bad-JSON case). The same counts appear on the previous commit `df44787` (checked: room_lifecycle 2, server_list 1, vote_panel 1, killcam 1, mobile_joystick 6, weapon_skins 6): pre-existing, not caused by this work. |

Failing tests: none. CI (`.github/workflows/godot-ci.yml`) now also runs the four new tests.

## Performance (no device numbers)
- Characters: part and material counts per look unchanged by the rebuild (40–52 parts, 14–22 materials, test log); the three torso parts per look went from 12-triangle boxes to 10-sided frustums (about 40 triangles each), roughly +80 triangles per soldier (an estimate from the mesh settings, not a profiler result). Draw calls unchanged (same materials).
- Camera: 0.92 µs per frame (desktop CPU, headless).
- Mobile UI: one fewer kill-feed row on phones (3 instead of 5 kept); no new textures or nodes besides the same controls.
- Real-device frame rate and memory: NOT VERIFIED.

## Files
Changed: `scripts/soldier_builder.gd`, `scripts/player.gd`, `scripts/look_control.gd`, `scripts/main.gd`, `scripts/ui/game_hud.gd`, `tests/test_look_control.gd` (one assertion now needs several events to reach the pitch limit because one event is capped), `.github/workflows/godot-ci.yml`.
New: `scripts/camera_feel.gd`, `tests/test_camera_feel.gd`, `tests/test_soldier_silhouettes.gd`, `tests/test_touch_layout.gd`, `tests/test_touch_look.gd`, `tools/qa/touch_layout_probe.gd`, `tools/qa/audit_touch_layout.gd`, `tools/qa/record_camera_run.gd`, `tools/qa/bench_camera_feel.gd`, evidence under `docs/qa/quality-overhaul/{characters,camera,mobile,video}`.
