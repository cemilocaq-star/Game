class_name CameraFeel extends RefCounted
## The one owner of the first-person camera's field of view and eye height. player.gd used to set the FOV from
## the aim blend in one place, the eye height in two more (slide, leaving the external view) and nothing else.
## Everything is smoothed with exp(-rate * dt) (so it does not depend on the frame rate) and the result is kept
## inside hard limits, so several effects can never add up to a lurch.
##
##   FOV   = aim blend of (HIP_FOV -> ADS_FOV)  +  speed kick * (1 - aim)        clamped to MIN_FOV..MAX_FOV
##   eye Y = stand or slide height, smoothed   +  landing dip
##
## The kicks only act at the hip: when aiming down sights the zoom wins and the sprint kick fades out with it.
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

const STAND_HEIGHT := 1.55
const SLIDE_HEIGHT := 1.05
const HEIGHT_RATE := 12.0
## Landing: a hard landing lowers the eye a little and it comes back at once. No dip for a soft landing.
const LAND_MIN_SPEED := 5.5
const LAND_DIP_PER_SPEED := 0.012
const LAND_DIP_MAX := 0.08
const LAND_RATE := 11.0
## The eye follows the landing impulse quickly but not instantly (no one-frame jump).
const LAND_ATTACK_RATE := 30.0

var fov := HIP_FOV
var height := STAND_HEIGHT
var dip := 0.0
var _impulse := 0.0
var _kick := 0.0
var _was_grounded := true
var _fall_speed := 0.0


## Back to the resting view (respawn, death, a teleport): no kick, no dip, standing height, hip FOV.
func reset(sliding: bool = false) -> void:
	_kick = 0.0
	dip = 0.0
	_impulse = 0.0
	fov = HIP_FOV
	height = SLIDE_HEIGHT if sliding else STAND_HEIGHT
	_was_grounded = true
	_fall_speed = 0.0


## Eye height the camera should have in the player's own frame (smoothed stand/slide height minus the landing dip).
func eye_height() -> float:
	return height - dip


## `aim` is the eased aim blend (0 hip, 1 fully aimed), `speed` the flat speed in m/s, `vertical_speed` the
## vertical velocity (negative while falling). Call once per frame; returns the new FOV in degrees.
func step(delta: float, aim: float, speed: float, sprinting: bool, sliding: bool, grounded: bool, vertical_speed: float) -> float:
	delta = clampf(delta, 0.0, 0.25)
	aim = clampf(aim, 0.0, 1.0)

	var kick_target := 0.0
	if sliding:
		kick_target = SLIDE_KICK
	elif sprinting and grounded:
		kick_target = SPRINT_KICK * clampf((speed - KICK_SPEED_FROM) / (KICK_SPEED_FULL - KICK_SPEED_FROM), 0.0, 1.0)
	var rate := KICK_RATE_UP if kick_target > _kick else KICK_RATE_DOWN
	_kick = lerpf(_kick, kick_target, smooth_factor(rate, delta))

	var wanted := lerpf(HIP_FOV, ADS_FOV, aim) + _kick * (1.0 - aim)
	wanted = clampf(wanted, MIN_FOV, MAX_FOV)
	fov = move_toward(fov, wanted, MAX_FOV_SPEED * delta)

	var height_target := SLIDE_HEIGHT if sliding else STAND_HEIGHT
	height = lerpf(height, height_target, smooth_factor(HEIGHT_RATE, delta))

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
