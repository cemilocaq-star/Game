class_name CameraFeel extends RefCounted
## The one owner of the first-person camera's field of view and eye height. player.gd used to set the FOV from
## the aim blend in one place, the eye height in two more (slide, leaving the external view) and nothing else.
## Everything is smoothed with exp(-rate * dt) (so it does not depend on the frame rate) and the result is kept
## inside hard limits, so several effects can never add up to a lurch.
##
##   FOV   = aim blend of (HIP_FOV -> ADS_FOV)  +  (speed kick + spawn bump) * (1 - aim)   clamped to MIN_FOV..MAX_FOV
##   eye Y = stand or slide height, smoothed   -  landing dip  -  spawn bump
##
## The kicks only act at the hip: when aiming down sights the zoom wins and the sprint kick fades out with it.
## Nothing is ever set from outside in one step: a jump keeps the sprint kick while airborne (a bunny hop does not
## pump the view), dying lets everything fade out under a lower speed limit, and a respawn opens the view with a
## short bump that starts and ends at rest (zero slope at both ends). `reset()` is the only hard cut and is meant
## for teleports that are a scene change anyway (changing map); the game's own deaths and respawns never use it.
## Pure maths on plain numbers, no node access: the player feeds it its state every frame (tests do the same).

const HIP_FOV := 86.0
const ADS_FOV := 68.0
const MIN_FOV := 64.0
const MAX_FOV := 94.0
## Extra degrees while sprinting / sliding. They never add: a slide replaces the sprint kick.
const SPRINT_KICK := 4.5
const SLIDE_KICK := 3.0
## Speed (m/s) from which the kick starts and at which it is complete (walking 6, sprinting 9).
const KICK_SPEED_FROM := 6.5
const KICK_SPEED_FULL := 8.8
## Exponential rates (1/s): quick to open up, slower to settle back.
const KICK_RATE_UP := 5.0
const KICK_RATE_DOWN := 3.5
## The FOV never moves faster than this, whatever the inputs do (degrees per second).
const MAX_FOV_SPEED := 160.0
## A jump or a fall keeps the sprint kick for this long (seconds airborne); a longer fall lets it fade.
const AIR_KICK_HOLD := 1.0
## After dying or respawning the FOV moves at most this fast for SETTLE_TIME seconds (degrees per second).
const SETTLE_TIME := 1.2
const SETTLE_FOV_SPEED := 40.0
## Respawn: the view opens by SPAWN_FOV degrees and the eye starts SPAWN_DROP lower, over SPAWN_TIME seconds, shaped
## by sin(pi * progress)^2 so it begins and ends at rest.
const SPAWN_TIME := 0.9
const SPAWN_FOV := 4.0
const SPAWN_DROP := 0.07

const STAND_HEIGHT := 1.55
const SLIDE_HEIGHT := 1.05
## Eye height follows stand / slide height as a critically damped spring (rad/s): it starts and ends at rest, never
## overshoots and is exact at any frame rate. (An exponential lerp starts at its top speed: a kick on the first frame.)
const HEIGHT_OMEGA := 20.0
## Landing: a hard landing lowers the eye a little and it comes back at once. No dip for a soft landing.
const LAND_MIN_SPEED := 5.5
const LAND_DIP_PER_SPEED := 0.012
const LAND_DIP_MAX := 0.08
const LAND_RATE := 11.0
## The eye follows the landing impulse quickly but not instantly (no one-frame jump).
const LAND_ATTACK_RATE := 30.0

var fov := HIP_FOV
var height := STAND_HEIGHT
var _height_velocity := 0.0
var dip := 0.0
var _impulse := 0.0
var _kick := 0.0
var _was_grounded := true
var _fall_speed := 0.0
var _air_time := 0.0
var _settle_left := 0.0
var _spawn_left := 0.0
var _spawn_bump := 0.0


## Back to the resting view (respawn, death, a teleport): no kick, no dip, standing height, hip FOV.
func reset(sliding: bool = false) -> void:
	_kick = 0.0
	dip = 0.0
	_impulse = 0.0
	fov = HIP_FOV
	height = SLIDE_HEIGHT if sliding else STAND_HEIGHT
	_height_velocity = 0.0
	_was_grounded = true
	_fall_speed = 0.0
	_air_time = 0.0
	_settle_left = 0.0
	_spawn_left = 0.0
	_spawn_bump = 0.0


## The player died: no hard cut. The kick, the zoom and the height ease back to rest, with the FOV limited to
## SETTLE_FOV_SPEED so even a full ADS-to-hip return is a glide.
func begin_death() -> void:
	_settle_left = SETTLE_TIME
	_spawn_left = 0.0


## The player respawned: the FOV and eye continue from where they are (nothing snaps), a pending landing is
## forgotten (the spawn point is not a fall), and the view opens with the spawn bump.
func begin_respawn() -> void:
	_settle_left = SETTLE_TIME
	_spawn_left = SPAWN_TIME
	_was_grounded = true
	_fall_speed = 0.0
	_air_time = 0.0


## Eye height the camera should have in the player's own frame (smoothed stand/slide height minus the landing dip
## and the spawn bump).
func eye_height() -> float:
	return height - dip - SPAWN_DROP * _spawn_bump


## `aim` is the eased aim blend (0 hip, 1 fully aimed), `speed` the flat speed in m/s, `vertical_speed` the
## vertical velocity (negative while falling). Call once per frame; returns the new FOV in degrees.
func step(delta: float, aim: float, speed: float, sprinting: bool, sliding: bool, grounded: bool, vertical_speed: float) -> float:
	delta = clampf(delta, 0.0, 0.25)
	aim = clampf(aim, 0.0, 1.0)
	_air_time = 0.0 if grounded else _air_time + delta

	var kick_target := 0.0
	if sliding:
		kick_target = SLIDE_KICK
	elif sprinting and (grounded or _air_time < AIR_KICK_HOLD):
		kick_target = SPRINT_KICK * clampf((speed - KICK_SPEED_FROM) / (KICK_SPEED_FULL - KICK_SPEED_FROM), 0.0, 1.0)
	var rate := KICK_RATE_UP if kick_target > _kick else KICK_RATE_DOWN
	_kick = lerpf(_kick, kick_target, smooth_factor(rate, delta))

	_spawn_bump = 0.0
	if _spawn_left > 0.0:
		_spawn_left = maxf(0.0, _spawn_left - delta)
		var wave := sin(PI * (1.0 - _spawn_left / SPAWN_TIME))
		_spawn_bump = wave * wave
	var wanted := lerpf(HIP_FOV, ADS_FOV, aim) + (_kick + SPAWN_FOV * _spawn_bump) * (1.0 - aim)
	wanted = clampf(wanted, MIN_FOV, MAX_FOV)
	var limit := SETTLE_FOV_SPEED if _settle_left > 0.0 else MAX_FOV_SPEED
	_settle_left = maxf(0.0, _settle_left - delta)
	fov = move_toward(fov, wanted, limit * delta)

	var height_target := SLIDE_HEIGHT if sliding else STAND_HEIGHT
	var offset := height - height_target
	var decay := exp(-HEIGHT_OMEGA * delta)
	var carried := (_height_velocity + HEIGHT_OMEGA * offset) * delta
	height = height_target + (offset + carried) * decay
	_height_velocity = (_height_velocity - HEIGHT_OMEGA * carried) * decay

	if grounded and not _was_grounded and _fall_speed < -LAND_MIN_SPEED:
		_impulse = minf(LAND_DIP_MAX, (-_fall_speed - LAND_MIN_SPEED) * LAND_DIP_PER_SPEED + 0.02)
	_impulse = lerpf(_impulse, 0.0, smooth_factor(LAND_RATE, delta))
	dip = lerpf(dip, _impulse, smooth_factor(LAND_ATTACK_RATE, delta))
	_was_grounded = grounded
	_fall_speed = vertical_speed
	return fov


## Share of the way to the target covered in `delta` seconds at `rate` (1/s), the same at any frame rate.
static func smooth_factor(rate: float, delta: float) -> float:
	return 1.0 - exp(-maxf(rate, 0.0) * maxf(delta, 0.0))
