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
- A signature set of parts per look (`_signature`), so the looks are no longer recolours: operator (chest radio and antenna,
  bedroll, tan thigh wraps), scout (scarf with tail, sock stripes, wristbands), neon (glowing core, spine light, glow rings),
  ghost (cross-chest strap with buckle, neck gaiter, throat mic, leg straps), vanguard (chest plate, gorget, pauldrons, shin
  guards), sentinel (cape, red sash, glowing web mark). Limb parts are rings centred on the bone, so they are correct on both sides.
- Body animation (`scripts/skeletal_avatar.gd`): the forward lean eases in and out instead of following raw speed, a landing
  after a jump dips and leans the body over a few frames (none for a hop under 0.3 s) and recovers, a slow weight shift while
  standing, and an emote now starts from an upright body (no lean or dip carried into it). All frame-rate independent.
- Face expressions: reviewed, not changed. Death, hurt, jump, fall, landing, surprise, cheer and sulk (used for the match win/lose
  poses `wave` / `defeat`) were already wired to state the network syncs; no new network messages were added.

### VERIFIED
- `tests/test_soldier_silhouettes.gd` (205 checks, mutation-checked): head scale range, every look has its own head/body
  proportions, torso is tapered cylinders with shoulders wider than the waist, face parts are under the scaled head, each look
  has its own signature parts (culled beyond 26 m) and none of another look's, budget per look (now 46-58 parts, 15-26 materials; limits 70 and 30).
- `tests/test_avatar_transitions.gd` (14 checks, mutation-checked twice): lean smooth (< 0.03 rad per frame) and back upright,
  standing sway bounded (<= 0.014 rad), landing dip 0.03-0.11 m built over several frames, no dip for a hop, same dip at 30/60/144 fps,
  emote right after a landing starts upright. `test_skeletal_avatar` was adjusted: after an emote the pose may keep the small standing sway
  (it used to compare the rotation to exactly zero).
- Existing `test_face_expression`, `test_face_sync`, `test_skeletal_avatar`, `test_character_motion_rig`,
  `test_third_person_view`: PASS.
- Renders: `docs/qa/quality-overhaul/characters/` (idle, run, side; `before_after_crop.png` is before on top, after below).

### NOT VERIFIED / NOT DONE
- The bodies are still primitive meshes pinned to the KayKit rig. No imported or hand-modelled meshes and no textures were added, so this
  is a richer low-poly build, not a new art asset set; whether it reaches the "professional" bar is a visual judgement the screenshots
  can show but a test cannot.
- No new animation clips were authored (the clips are the rig's own); the transitions above are procedural layers on top of them.
- Face LOD cost was not re-measured (no change to the face code). Looks at game distance on a phone screen were not reviewed on a device.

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
- Button states (`scripts/ui/icon_button.gd`, `scripts/main.gd`): phone buttons rest at 62 % plate opacity (the scene shows
  through) and fill up under a finger; Slide and Jump go **passive** (dimmed, icon greyed) when stamina is below their cost
  (12 and 8, the values the player and server check) and stay pressable because the server decides; nothing is shown passive while dead.
- The 172×40 health/stamina panel is unchanged. Six action buttons, double-tap Jump = dash, stick edge = sprint stay as they were.

### VERIFIED
- `tests/test_touch_buttons.gd` (33 checks, mutation-checked twice): rest opacity of every phone button, fill-up under a finger, passive
  thresholds, a passive button still presses its action, shared icon set, nothing passive while dead. Screenshot with the
  states: `docs/qa/quality-overhaul/mobile/after_states_19.5x9.png` (Fire pressed, Slide and Jump passive).
- `tests/test_touch_layout.gd` (1024 checks, now also covering the grenade chip, mutation-checked twice) on 16:9, 18:9, 19.5:9, 20:9, each also with a 24 px side
  inset (notch): every touch control on screen, >= 20 px from the edge, >= 12 px from each other, no overlap with the HUD, targets
  >= 52 logical px, vitals panel still 172×40, joystick in the left third, Fire in the right half, buttons cover < 20 % of the look area.
- `tests/test_touch_look.gd` (13 checks): joystick and look finger at the same time, a second finger is ignored while the
  first owns the look, release of the joystick leaves the look alone, a drag over the joystick area does not turn the view, a 4000 px
  stray drag turns at most 0.3 rad. `test_touch_multitouch`, `test_mobile_joystick`, `test_look_control` PASS.
- Screenshots `docs/qa/quality-overhaul/mobile/before_*.png` / `after_*.png` (the menu login overlay visible behind the HUD is
  a harness artifact of the offline capture, not part of the HUD).

### NOT VERIFIED
- Real multi-touch on a device (the tests send synthetic events), real notch / gesture-bar insets, thumb reach on different hands and phone sizes, and button transparency over real gameplay.
- Icons were checked to come from one shared set (`ui_icons`) but were not redrawn; whether the 0.62 rest opacity reads well over real
  bright scenes on a phone is not verified (only over the menu backdrop in the offline capture).

## Phase 5/6 — Integration and regression

| Test | Result | Evidence |
|---|---|---|
| Character tests | PASS | `test_soldier_silhouettes` (205), `test_avatar_transitions` (14), `test_face_expression`, `test_face_sync`, `test_skeletal_avatar`, `test_character_motion_rig`, `test_ghost_rig_animation`: exit 0, no script errors |
| Camera tests | PASS | `test_camera_feel` 33 checks, `test_third_person_view`, `test_weapon_view_integration`, `test_weapon_viewmodel_anim` |
| Mobile UI tests | PASS | `test_touch_layout` 1024 checks, `test_touch_buttons` 33, `test_touch_look` 13, `test_touch_multitouch`, `test_mobile_joystick`, `test_ui_hud`, `test_menu_phone_layout` |
| Multiplayer regression | PASS | all six online scripts (`run_online`, `run_competitive`, `run_open_server`, `run_abuse`, `run_reconnect`, `run_stamina_online`) exit 0 |
| Stamina | PASS | `test_stamina` (unchanged rules) |
| Full regression | PASS with known noise | `tools/qa/run_regression.py`: 84 tasks (re-run after the last changes), every exit code 0, no SCRIPT ERROR. The runner's own exit code is 1 because 5 tests print engine ERROR lines at exit (renderer leak notices, `"sprint" InputMap action`, `unknown peer`, a deliberate bad-JSON case; `test_vote_panel` shows one only on some runs). The same counts appear on the earlier commit `df44787` (checked: room_lifecycle 2, server_list 1, vote_panel 1, killcam 1, mobile_joystick 6, weapon_skins 6): pre-existing, not caused by this work. All six online scripts pass again after the last changes. |

Failing tests: none. CI (`.github/workflows/godot-ci.yml`) now also runs the six new tests.

## Performance (no device numbers)
- Characters, measured with `tools/qa/measure_soldier_cost.gd` (12 soldiers, two of each look, no map, software GL; draw calls and
  primitives of one frame, not device frame time): before this branch's character work (`c26c553`) 568 draw calls / 154,758
  primitives; now 634 draw calls (+66, +11.6 %, about +5.5 per soldier) / 161,582 primitives (+4.4 %) at 6 m. At 40 m the soldiers
  cost 568 draw calls (same as before) because the small signature parts are culled beyond 26 m (`SIGNATURE_DRAW_DISTANCE`); primitives +1 %.
  Each soldier is still about 47 separate meshes (one draw call each, no batching): that is the existing design, and 12 soldiers
  near the camera are already ~570 draw calls before this change. Per look the part count went from 40-52 to 46-58 and materials from 14-22 to 15-26. Device frame time: NOT VERIFIED.
- Camera: 0.92 µs per frame (desktop CPU, headless).
- Mobile UI: one fewer kill-feed row on phones (3 instead of 5 kept); no new textures or nodes besides the same controls.
- Real-device frame rate and memory: NOT VERIFIED.

## Files
Changed: `scripts/soldier_builder.gd`, `scripts/player.gd`, `scripts/look_control.gd`, `scripts/main.gd`, `scripts/ui/game_hud.gd`, `tests/test_look_control.gd` (one assertion now needs several events to reach the pitch limit because one event is capped), `.github/workflows/godot-ci.yml`.
Also changed: `scripts/skeletal_avatar.gd`, `scripts/ui/icon_button.gd`, `tests/test_skeletal_avatar.gd` (sway tolerance).
New: `scripts/camera_feel.gd`, `tests/test_avatar_transitions.gd`, `tests/test_touch_buttons.gd`, `tests/test_camera_feel.gd`, `tests/test_soldier_silhouettes.gd`, `tests/test_touch_layout.gd`, `tests/test_touch_look.gd`, `tools/qa/touch_layout_probe.gd`, `tools/qa/audit_touch_layout.gd`, `tools/qa/record_camera_run.gd`, `tools/qa/bench_camera_feel.gd`, `tools/qa/measure_soldier_cost.gd`, evidence under `docs/qa/quality-overhaul/{characters,camera,mobile,video}`.

---

# Round 3 — Character model rework (skinned meshes, PBR atlas)

The six characters were rebuilt. Before this round each soldier was about 47 primitive parts (boxes, capsules,
spheres) bolted to bones; the torso floated above the pelvis, clothing had no volume and gear was a handful of
slabs. Now each soldier is **one continuous skinned mesh** with real UVs, normals, tangents and a PBR material.

## IMPLEMENTED
- `scripts/soldier_mesh_kit.gd` — procedural mesh kit: super-elliptic tubes with smooth normals, boxes, ellipsoids,
  cones, ribbons; per-vertex 4-bone skin weights (smooth chains for body parts, single-bone for rigid gear);
  tangents; atlas UVs inset per material cell; 2–3 surfaces (main PBR, glow, team colour).
- `scripts/soldier_looks.gd` — geometry of the six looks (body proportions, sleeves, trousers, boots, gloves and
  per-character gear). Every accessory is real geometry: helmets, goggles, headsets, hoods, masks, scarf, bags,
  plate carriers, pouches, packs, holsters, pauldrons with spikes, capes, bracers, glow visors.
- `scripts/soldier_textures.gd` + `tools/art/bake_soldier_textures.gd` — procedural PBR maps per look
  (albedo/normal 256², roughness-metal-cavity 128², 14 material cells in a 4×4 atlas); baked PNGs are committed in
  `assets/characters/soldier/`; a runtime bake is the fallback before the first import. Mipmaps are generated at load.
- `scripts/soldier_builder.gd` rewritten on top of the kit (same public API). Head scale lives on a plain `HeadScale`
  node under the head attachment (a BoneAttachment3D overwrites its own scale every frame; the old head scale was
  silently lost — fixed).
- Face system kept (eyes, brows, mouth, blink, gaze, state expressions); parts re-seated in front of the new skin.
- Silhouettes: operator (tactical, helmet+NVG+plate carrier+backpack), scout (cap, ponytail, shades, striped jersey,
  shorts, messenger bag), neon (visor helmet, glowing cuirass core, battery pack, glow rings), ghost (closed hood,
  balaclava, flipped-up NV binoculars, chest straps, drop holsters), vanguard (broad iron knight: dome helmet, T visor,
  pauldrons with spikes, tassets, greaves), sentinel (open hood, white spider mask, cape, red harness, web shooters).
- Fixes found by the new test: boot collar was narrower than the leg (leg poked through), vanguard belt was
  narrower than its waist (belt now follows the look's waist), operator holster was buried in the thigh (now on the
  outside, bound to the upper leg), cuff/thumb/sole/instep were bound across joints (now rigid on one bone).
- `tests/test_soldier_meshes.gd` (312 checks) replaces `test_soldier_silhouettes.gd`; CI workflow updated.

## VERIFIED (headless engine, software renderer, on the dev machine)
- `test_soldier_meshes`: 312 checks pass. Per look: triangle/vertex/surface budgets, finite data, unit normals,
  weights sum to 1 on valid bones, UVs inside their atlas cell, winding (<0.5 % inverted), few degenerate triangles,
  every gear part emerges from the body (none buried), face parts in front of the skin, skin edge stretch inside
  0.4–2.6× over 9 clips (Idle, Running_A, Aiming, Reload, Jump, Death, Cheer, Throw, Sit), forearms stay out of
  the torso, silhouettes pairwise different, textures exist and carry normal/roughness/metal data.
- Full regression `tools/qa/run_regression.py`: 84 tasks, 0 failing. Engine-error counts unchanged from the
  earlier baseline (mobile_joystick 6, room_lifecycle 2, server_list 1, vote_panel 1, weapon_skins 6; pre-existing).
- Touch layout test (1024 checks, four aspect ratios) passes. The layout audit still lists GrenadeButton inside
  WeaponCard: that is the grenade slot drawn in the weapon card, a deliberate tap target, excluded by the test.
- Renders (software GL): `docs/qa/character-rework/{before,after}_<look>_{front,three_quarter,side,back,face,gameplay,sheet}.png`.
  Mobile layout renders: `docs/qa/character-rework/mobile/touch_*.png`.

## Performance (software renderer; NOT device numbers)
| | c884c49 (primitives) | this round |
|---|---|---|
| 12 soldiers at 6 m, draw calls | 634 | 158 |
| primitives | 161,582 | 139,238 |
| triangles per soldier | n/a (47 parts) | 4,508–5,628 |
| mesh+texture first build per look (headless, dev PC) | n/a | 28–94 ms, repeat build 4–6 ms |
Texture memory: 6 looks × (256² albedo + 256² normal + 128² rm, mipmapped, uncompressed) ≈ 4 MB if all looks load.

## NOT VERIFIED
- Anything on a real Android device: frame time, memory, thermals, first-spawn hitch, multitouch feel, thumb reach,
  notch/cutout behaviour. Draw-call counts above are not frame rates.
- VRAM texture compression is not enabled (textures import lossless); not measured on a device.
- The meshes are procedural, not hand-modelled in a DCC tool (no Blender here); the look is stylised low-poly but
  an artist pass would still improve hands, fine fabric detail and the knit/rib texture (rib cells alias into
  horizontal bands on tubes with stretched UVs).
- Camera and mobile controls were not changed in this round (stage-2 code and evidence stay: `docs/qa/quality-overhaul/`;
  their tests pass). No new camera video was recorded.
- Face expressions were not re-captured per game state in this round; `test_face_expression`/`test_face_sync`
  (state mapping) pass, and close-ups are in `after_<look>_face.png`.

## Phase 5 — texture quality, camera continuity, touch layout on 7 ratios

Seamless metric-UV textures with VRAM compression (committed `.import` files), a camera that no longer snaps on sprint-jump, death
and respawn (before/after video and traces), a narrower phone weapon card with a strict 12-unit clearance test on 4:3 to 21:9, and
repaired QA capture tools. Details, numbers, evidence and the NOT VERIFIED list: `docs/qa/phase5/README.md`.
