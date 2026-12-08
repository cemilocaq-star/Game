class_name StaminaModel
extends RefCounted
## Stamina rules shared by the authoritative server body (oxenwar_server_player.gd) and the locally
## predicted player (player.gd), so the two cannot drift apart (the same idea as CharacterMovement).
##
## Rules:
##  - Sprinting costs SPRINT_DRAIN per second. It needs a forward movement input, so holding the key while
##    standing still or backing up neither sprints nor drains.
##  - Spending stamina (sprint, slide, jump, dash) pauses the regeneration for REGEN_DELAY seconds.
##  - When the bar reaches 0 the player is EXHAUSTED: the sprint stops and cannot start again until the bar
##    has refilled to RECOVER_AT. Before this lock a player at 0 regenerated a sliver every frame and
##    sprinted again, which made the sprint effectively endless.
##  - Regeneration is REGEN per second. Emptying the bar adds a longer pause (EXHAUSTED_DELAY) and the refill
##    is slower while exhausted (EXHAUSTED_REGEN), so holding the sprint key down cannot keep the sprint going
##    for more than about 40 % of the time.

const MAX := 100.0
const SPRINT_DRAIN := 15.0
const SLIDE_DRAIN := 5.0
const REGEN := 20.0
## Pause before the bar refills after any spending.
const REGEN_DELAY := 0.5
## Longer pause after the bar was emptied.
const EXHAUSTED_DELAY := 0.8
## Refill speed while exhausted (slower than REGEN: being out of breath lasts).
const EXHAUSTED_REGEN := 12.0
## An exhausted player may sprint again once the bar is back at this level (40 %).
const RECOVER_AT := 40.0
## Forward part of the move input (y is negative when pushing forward) needed to sprint.
const SPRINT_FORWARD_MIN := 0.1

var _value := MAX
## Current stamina, 0..MAX. Writing it is "spending or refilling": a drop pauses the refill and 0 locks the sprint.
var value: float:
	get:
		return _value
	set(next):
		_assign(next)
var exhausted := false
## Seconds until the bar starts to refill.
var regen_wait := 0.0


func _assign(next: float) -> void:
	if not is_finite(next):
		return
	var clean := clampf(next, 0.0, MAX)
	if clean < _value:
		regen_wait = maxf(regen_wait, REGEN_DELAY)
	_value = clean
	if _value <= 0.0:
		exhausted = true
		regen_wait = maxf(regen_wait, EXHAUSTED_DELAY)


## Full bar, no lock (spawn, new life, new room).
func reset() -> void:
	value = MAX
	exhausted = false
	regen_wait = 0.0


## Takes the server's numbers without starting a regeneration pause: the client shows and predicts from the
## authoritative state. A server that says "not exhausted" always wins, so the lock cannot get stuck.
func apply_server(server_value: float, server_exhausted: bool) -> void:
	if not is_finite(server_value):
		return
	value = server_value
	exhausted = server_exhausted
	if value <= 0.0:
		exhausted = true
	if not exhausted and value > 0.0:
		regen_wait = minf(regen_wait, REGEN_DELAY)


## True when the player may sprint now. `move` is the move input (x strafe, y forward is negative).
func can_sprint(wants_sprint: bool, move: Vector2) -> bool:
	if not wants_sprint or exhausted or value <= 0.0:
		return false
	return move.length() > 0.1 and move.y < -SPRINT_FORWARD_MIN


## Advances one frame. `sprinting` must already be the result of can_sprint (or false).
func tick(delta: float, sprinting: bool, sliding: bool) -> void:
	if sliding:
		value = value - SLIDE_DRAIN * delta
	elif sprinting:
		value = value - SPRINT_DRAIN * delta
		# Sprinting itself keeps the refill off, even with a tiny frame time.
		regen_wait = maxf(regen_wait, REGEN_DELAY)
	else:
		if regen_wait > 0.0:
			regen_wait = maxf(0.0, regen_wait - delta)
		else:
			value = minf(MAX, value + (EXHAUSTED_REGEN if exhausted else REGEN) * delta)
	if exhausted and value >= RECOVER_AT:
		exhausted = false


## Seconds of sprinting a full bar lasts (for the documentation and the balance test).
static func full_sprint_seconds() -> float:
	return MAX / SPRINT_DRAIN
