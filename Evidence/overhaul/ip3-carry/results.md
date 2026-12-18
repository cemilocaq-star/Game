# IP-3 carry evidence (headless, 2026-12-18)
## test_bomb_carry
PASS: bomb carry (49 checks): assignment, carrier-only plant, drop on death/disconnect/team change, pick-up guards, phase guards, snapshot sanitiser, fuzz invariants
## test_bomb_rush_objective
PASS: Bomb Rush plant/defuse timing, range checks, detonation, elimination and mode guards
## test_hud_overlap
PASS: 5506 HUD overlap, notice, objective and shortcut checks
## online competitive test (real UDP server + 2 clients)
ONLINE_RESULT A PASS checks=42
ONLINE_RESULT B PASS checks=25
COMPETITIVE ONLINE TEST PASSED

## mutation checks of test_bomb_carry (each mutation must make it fail)
- step without may_plant -> 'a plant by somebody who is not the carrier never completes' fails
- no pick-up range check -> 'too far away' and 'just outside' fail
- death does not drop -> 3 checks fail
- any team may carry -> assignment checks fail
