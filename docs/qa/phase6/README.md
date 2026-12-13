# Phase 6: the tournament town (OxenWar identity)

Concept: OxenWar is a tournament held in a walled town whose emblem is the ox. The map stops being a neutral arena and
becomes that town: the clock tower counts the round, the bell marks every phase, the stands outside the walls cheer for
the side that scores, and now and then the festival herd comes through an avenue.

Status labels: IMPLEMENTED = in the code; VERIFIED = a passing test or a real check named below; NOT VERIFIED = not
checked on real hardware or by ear.

## What was added

| Feature | Where | Status |
|---|---|---|
| **OX STAMPEDE** world event: 3 s horn and lane marking, then five oxen run one of the two 3 m avenues (x = ±16, 43 m long). Standing in the lane when the herd reaches you is death with no credit, kill feed `THE HERD / OX STAMPEDE`. Dodge by leaving the lane or taking high ground. Blocked in competitive and demolition; FFA, TDM, KOTH only. Server-authoritative, deterministic from the event clock. | `scripts/ox/ox_stampede.gd`, `scripts/meme_events.gd`, `scripts/oxenwar_network.gd` | VERIFIED (`test_ox_stampede`), mutation-checked |
| Stampede picture on clients: lane marking, herd with gallop animation, dust, horn and hoofbeat | `scripts/ox/ox_stampede_fx.gd`, `scripts/main.gd` | VERIFIED visually (video) and by `test_ox_assets`, `test_ox_integration` |
| Low-poly ox model and heraldic ox crest (merged vertex-colour mesh, 6 draw calls) | `scripts/ox/ox_model.gd` | VERIFIED (`test_ox_assets`) |
| Four synthesized sounds: horn, bronze bell, crowd cheer, hoofbeat loop | `scripts/ox/ox_audio.gd` | Length, level, loop seam VERIFIED by test. **Sound quality NOT VERIFIED: nobody listened** |
| **Tribune crowd**: 390 spectators (240 on touch devices) on stepped stands outside the walls, blue on the west and red on the east, in ox-horn caps. A kill makes the killer's stand jump; streaks and round wins start a wave and a roar | `scripts/ox/ox_crowd.gd` | VERIFIED (`test_ox_town`, `test_ox_integration`, renders) |
| **Living clock tower**: the painted hands are replaced by hands that turn. Short hand = minutes left, long hand = seconds left; wall-clock time when no round runs. Dial ticks and an ox crest on all four faces | `scripts/ox/ox_town.gd` | VERIFIED (`test_ox_town`: hand directions checked on all four faces) |
| **Bell**: swings and tolls at round start, every phase change, three times at round end | `scripts/ox/ox_town.gd` | Swing and strike logic VERIFIED; sound NOT VERIFIED by ear |

The map builder and its collision were not touched: the Citadel fingerprint is identical before and after
(`full=true 19498d42…`, `full=false 3e3b60db…`), so server and client geometry cannot diverge. Everything visual is
added by `main.gd` on the client only.

## Before / after

`before/` is the unmodified Citadel (captured with `tools/qa/capture_maps.gd`), `after/` uses the same cameras
(`tools/qa/capture_ox_world.gd`).

* overview: `before/before_overview.jpg` / `after/after_overview.jpg`
* eye level: `before/before_eye_0..3.jpg` / `after/after_eye_0..3.jpg`
* tribune: `after/tribune_calm.jpg`, `tribune_cheer.jpg`, `tribune_wave.jpg`, `tribune_from_wall.jpg`, `tribune_red_side.jpg`, `crowd_close_blue.jpg`, `crowd_close_red.jpg`
* clock and bell: `after/clock_4m32.jpg`, `clock_1m35.jpg`, `bell_swinging.jpg`
* ox: `after/ox_model_preview.jpg`
* stampede: `ox_stampede_gameplay.mp4` (7.7 s, 15 fps, rendered frame by frame with the real FX node and the shared
  timeline; software GL, so it shows what happens, not real-time frame rate) and `after/stampede_sequence.jpg`

## Tests

New: `test_ox_stampede` (timeline, hit rule, real-map corridor clearance, server integration, event policy),
`test_ox_assets` (audio, ox model, stampede picture), `test_ox_town` (clock, bell, crowd, reactions, no physics),
`test_ox_integration` (inside the real `main.gd`).

Full regression (`tools/qa/run_regression.py`): see the numbers in the final report; online suites (online, competitive,
open server, stamina, abuse, reconnect) all exit 0.

Mutation checks on the stampede rules (lane position, hit radius, speed) were detected by the tests.

A bug the headless tests could not see: in the GL compatibility renderer a MultiMesh without instance colours loses the
mesh's vertex colours, which rendered the whole crowd black. Found in the renders, fixed (`use_colors` with white
instance colours); the render evidence is what guards it.

## Cost (software GL counters, `tools/qa/measure_ox_cost.gd`, `render_cost_desktop.txt`)

Town on versus off, desktop density: +8 to +26 draw calls and +21k to +43k primitives depending on how much of the
stands is in view. Touch devices use density 0.45 (240 spectators, about 23k triangles for both stands). Crowd and
stands cast no shadows. These are counters, not frame times: **device FPS NOT VERIFIED**.

## NOT VERIFIED

* Everything on a real Android device (frame rate, heat, touch with the new stampede toast, audio output).
* How the four synthesized sounds sound.
* Stampede feel in a real multiplayer match with latency (the server logic and the snapshot path are tested; real
  clients over a real network are not).
* Camera shake near the herd was not implemented.
