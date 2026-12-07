extends RefCounted
## Face rules for the soldiers, as plain data and pure functions (the moving parts are in face_rig.gd):
## the expressions, which one to show, each look's personality (eye size, resting mood, exaggeration, blink and
## gaze habits, one signature quirk), the blink curve, quirk offsets and the geometry of the smile line.
##
## A pose is a Dictionary of numeric channels (see BASE). Brows: brow_roll > 0 tilts the inner ends up (worried),
## < 0 down (angry); lid_up / lid_lo are the fraction of the eye covered by the upper / lower lid; lid_slant > 0
## slants the upper lid angrily (inner end lower), < 0 sadly; wide scales the eye, pupil the pupil;
## open / mouth_w / smile / tilt shape the mouth (smile < 0 is a frown); tongue and ko (knocked out: X eyes) are flags.

const NEUTRAL := "neutral"
const CHEER := "cheer"
const HURT := "hurt"
const FOCUS := "focus"
const SURPRISE := "surprise"
const FALL := "fall"
const SAD := "sad"
const DEAD := "dead"
## The moving-about faces: effort while running, an open "o" in the air, a wince on a hard landing.
const RUN := "run"
const JUMP := "jump"
const LAND := "land"
## The big emotions (each must look clearly different from every other) and the subtler gameplay faces.
const EMOTIONS := [NEUTRAL, CHEER, HURT, FOCUS, SURPRISE, FALL, SAD, DEAD]
const ACTIONS := [RUN, JUMP, LAND]
const ALL := [NEUTRAL, CHEER, HURT, FOCUS, SURPRISE, FALL, SAD, DEAD, RUN, JUMP, LAND]

const HURT_SECONDS := 0.7
const STARTLE_SECONDS := 0.9
## In the air this long (not jumping up and landing) the face screams.
const FALL_AIR_SECONDS := 0.9
const BLINK_SECONDS := 0.17
## A landing after at least this long in the air makes a wince (longer falls hold it longer).
const LAND_MIN_AIR := 0.35
const LAND_SECONDS := 0.3
## Ground speed (m/s) from which the running face shows, and the lower speed it ends at (no flicker at the edge).
const RUN_SPEED_ON := 5.0
const RUN_SPEED_OFF := 4.0
## In the air longer than this (and not yet a long fall) shows the jump face; shorter blips (steps) are ignored.
const JUMP_AIR_SECONDS := 0.12

const BASE := {
	"brow_lift": 0.0, "brow_roll": 0.0, "lid_up": 0.0, "lid_lo": 0.0, "lid_slant": 0.0, "wide": 1.0, "pupil": 1.0,
	"open": 0.0, "mouth_w": 1.0, "smile": 0.3, "tilt": 0.0, "tongue": 0.0, "ko": 0.0,
}
const CHANNELS := ["brow_lift", "brow_roll", "lid_up", "lid_lo", "lid_slant", "wide", "pupil", "open", "mouth_w", "smile", "tilt", "tongue", "ko"]
## The channels a masked soldier can still show (everything above the mouth).
const EYE_CHANNELS := ["brow_lift", "brow_roll", "lid_up", "lid_lo", "lid_slant", "wide", "pupil", "ko"]
## Typical size of a visible change in each channel; poses are compared in these units.
const CHANNEL_SCALE := {
	"brow_lift": 0.02, "brow_roll": 0.5, "lid_up": 0.3, "lid_lo": 0.3, "lid_slant": 0.3, "wide": 0.15, "pupil": 0.3,
	"open": 0.5, "mouth_w": 0.4, "smile": 0.6, "tilt": 0.15, "tongue": 1.0, "ko": 1.0,
}

## What each expression changes relative to BASE.
const EXPRESSIONS := {
	NEUTRAL: {},
	CHEER: {"brow_lift": 0.008, "brow_roll": 0.12, "lid_lo": 0.38, "pupil": 1.1, "open": 0.5, "mouth_w": 1.35, "smile": 1.0, "tongue": 1.0},
	HURT: {"brow_lift": 0.012, "brow_roll": 0.55, "lid_up": 0.55, "lid_lo": 0.2, "lid_slant": -0.1, "pupil": 0.7, "open": 1.0, "mouth_w": 0.7, "smile": -0.4},
	FOCUS: {"brow_lift": -0.008, "brow_roll": -0.55, "lid_up": 0.38, "lid_slant": 0.3, "pupil": 0.9, "mouth_w": 0.85, "smile": -0.1},
	SURPRISE: {"brow_lift": 0.022, "brow_roll": 0.1, "wide": 1.2, "pupil": 0.55, "open": 0.8, "mouth_w": 0.6, "smile": 0.0},
	FALL: {"brow_lift": 0.02, "brow_roll": 0.7, "wide": 1.12, "pupil": 0.4, "open": 1.3, "smile": -0.25},
	SAD: {"brow_lift": 0.008, "brow_roll": 0.6, "lid_up": 0.35, "lid_slant": -0.35, "pupil": 0.85, "mouth_w": 0.9, "smile": -0.7},
	DEAD: {"brow_roll": 0.4, "open": 0.45, "mouth_w": 0.9, "smile": -0.3, "tongue": 1.0, "ko": 1.0},
	RUN: {"brow_roll": -0.2, "lid_up": 0.1, "open": 0.25, "mouth_w": 0.9, "smile": 0.0, "pupil": 0.95},
	JUMP: {"brow_lift": 0.01, "wide": 1.08, "open": 0.35, "mouth_w": 0.8, "smile": 0.2},
	LAND: {"brow_lift": 0.004, "brow_roll": 0.35, "lid_up": 0.5, "lid_lo": 0.15, "open": 0.5, "mouth_w": 0.8, "smile": -0.4, "pupil": 0.8},
}
## Where the eyes look in an expression ("wander" = natural glances).
const GAZE := {
	NEUTRAL: "wander", CHEER: "wander", SAD: "wander", HURT: Vector2(0.35, -0.55), FOCUS: Vector2(0.0, 0.0),
	SURPRISE: Vector2(0.0, 0.45), FALL: Vector2(0.0, 0.7), DEAD: Vector2(0.0, 0.0),
	RUN: Vector2(0.0, 0.05), JUMP: Vector2(0.0, 0.25), LAND: Vector2(0.0, -0.35),
}

## The six looks. mask = the lower face is hidden, so everything is said with the eyes (eye_gain exaggerates them).
## rest = the resting mood (a deviation from BASE); gain = how exaggerated the expressions are; blink / gaze_*
## / quirk_interval are (min, max) seconds; quirk = the look's signature idle trick.
const PERSONALITIES := {
	"operator": {
		"mask": false, "eye": 1.0, "pupil_size": 1.0, "brow_size": Vector2(1.0, 1.0), "brow_color": Color("#EDE6D0"),
		"rest": {"smile": 0.1}, "rest_right": {}, "gain": 1.0, "eye_gain": 1.0,
		"blink": Vector2(2.5, 5.0), "gaze_interval": Vector2(1.0, 2.6), "gaze_range": Vector2(0.45, 0.2),
		"quirk": "wink", "quirk_interval": Vector2(7.0, 12.0),
	},
	"scout": {
		"mask": false, "eye": 1.15, "pupil_size": 1.15, "brow_size": Vector2(0.8, 0.8), "brow_color": Color("#F4EFE1"),
		"rest": {"brow_lift": 0.004, "smile": 0.55}, "rest_right": {}, "gain": 1.3, "eye_gain": 1.0,
		"blink": Vector2(1.5, 3.5), "gaze_interval": Vector2(0.6, 1.4), "gaze_range": Vector2(0.7, 0.3),
		"quirk": "double_blink", "quirk_interval": Vector2(5.0, 9.0),
	},
	"neon": {
		"mask": false, "eye": 1.0, "pupil_size": 0.95, "brow_size": Vector2(1.1, 0.9), "brow_color": Color("#DFFBFF"),
		"rest": {"lid_up": 0.2, "smile": 0.55, "tilt": 0.14}, "rest_right": {}, "gain": 0.95, "eye_gain": 1.0,
		"blink": Vector2(3.0, 6.0), "gaze_interval": Vector2(1.4, 3.2), "gaze_range": Vector2(0.5, 0.15),
		"quirk": "brow_wiggle", "quirk_interval": Vector2(6.0, 10.0),
	},
	"ghost": {
		"mask": true, "eye": 0.9, "pupil_size": 0.85, "brow_size": Vector2(1.15, 1.2), "brow_color": Color("#E8EDF2"),
		"rest": {"brow_roll": -0.15, "lid_up": 0.12}, "rest_right": {}, "gain": 1.0, "eye_gain": 1.35,
		"blink": Vector2(4.0, 8.0), "gaze_interval": Vector2(2.0, 4.0), "gaze_range": Vector2(0.3, 0.1),
		"quirk": "stare", "quirk_interval": Vector2(8.0, 14.0),
	},
	"vanguard": {
		"mask": true, "eye": 1.0, "pupil_size": 1.0, "brow_size": Vector2(1.3, 1.4), "brow_color": Color("#1E2128"),
		"rest": {"brow_roll": -0.22, "lid_up": 0.15}, "rest_right": {}, "gain": 1.1, "eye_gain": 1.3,
		"blink": Vector2(3.0, 5.0), "gaze_interval": Vector2(1.8, 3.5), "gaze_range": Vector2(0.4, 0.15),
		"quirk": "eye_roll", "quirk_interval": Vector2(7.0, 12.0),
	},
	"sentinel": {
		"mask": true, "eye": 1.1, "pupil_size": 1.05, "brow_size": Vector2(1.0, 1.0), "brow_color": Color("#FFFFFF"),
		"rest": {"brow_roll": 0.05}, "rest_right": {"brow_lift": 0.012, "brow_roll": 0.12}, "gain": 1.2, "eye_gain": 1.35,
		"blink": Vector2(2.0, 4.0), "gaze_interval": Vector2(0.7, 1.6), "gaze_range": Vector2(0.8, 0.2),
		"quirk": "side_glance", "quirk_interval": Vector2(5.0, 9.0),
	},
}
const QUIRK_SECONDS := {"wink": 0.5, "double_blink": 0.5, "brow_wiggle": 0.8, "stare": 6.0, "eye_roll": 1.0, "side_glance": 1.0}


static func personality(look: String) -> Dictionary:
	return PERSONALITIES.get(look, PERSONALITIES["operator"])


static func expression_deviation(expression: String) -> Dictionary:
	return EXPRESSIONS.get(expression, EXPRESSIONS[NEUTRAL])


## The pose a look shows in an expression: BASE + the look's resting mood + the expression, exaggerated by
## the look's gain (eye channels by eye_gain on top for masked looks) and kept in sensible bounds.
static func resolve(look: String, expression: String) -> Dictionary:
	var person := personality(look)
	var rest: Dictionary = person.rest
	var deviation := expression_deviation(expression)
	var result := {}
	for channel in CHANNELS:
		var base_value := float(BASE[channel])
		var value := base_value + float(rest.get(channel, 0.0))
		if deviation.has(channel):
			var gain := float(person.gain)
			if bool(person.mask) and channel in EYE_CHANNELS:
				gain *= float(person.eye_gain)
			if channel == "tongue" or channel == "ko":
				gain = 1.0
			value += (float(deviation[channel]) - base_value) * gain
		result[channel] = value
	if expression == SURPRISE or expression == FALL:
		result["lid_up"] = 0.0  # eyes wide open: no resting droop
	result["lid_up"] = clampf(result["lid_up"], 0.0, 0.7)
	result["lid_lo"] = clampf(result["lid_lo"], 0.0, 0.6)
	result["wide"] = clampf(result["wide"], 0.9, 1.35)
	result["pupil"] = clampf(result["pupil"], 0.35, 1.4)
	result["open"] = clampf(result["open"], 0.0, 1.6)
	result["smile"] = clampf(result["smile"], -1.0, 1.2)
	result["mouth_w"] = clampf(result["mouth_w"], 0.4, 1.8)
	return result


## How different two poses look, in "visible change" units (see CHANNEL_SCALE). eyes_only ignores the mouth.
static func pose_distance(a: Dictionary, b: Dictionary, eyes_only: bool = false) -> float:
	var total := 0.0
	for channel in CHANNELS:
		if eyes_only and not channel in EYE_CHANNELS:
			continue
		var difference := (float(a[channel]) - float(b[channel])) / float(CHANNEL_SCALE[channel])
		total += difference * difference
	return sqrt(total)


## What the face should show, from the synced state of the soldier. state keys (all optional): dead, hurt_left,
## air_seconds, startle_left, land_left, cheering, sulking, shooting, running. Knocked out beats everything,
## then a fresh hit, a long fall, the landing wince, a startle, the result pose / emote (sulking, cheering),
## the jump face, shooting, and finally the running face.
static func choose(state: Dictionary) -> String:
	if bool(state.get("dead", false)):
		return DEAD
	if float(state.get("hurt_left", 0.0)) > 0.0:
		return HURT
	var air := float(state.get("air_seconds", 0.0))
	if air >= FALL_AIR_SECONDS:
		return FALL
	if float(state.get("land_left", 0.0)) > 0.0:
		return LAND
	if float(state.get("startle_left", 0.0)) > 0.0:
		return SURPRISE
	if bool(state.get("sulking", false)):
		return SAD
	if bool(state.get("cheering", false)):
		return CHEER
	if air >= JUMP_AIR_SECONDS:
		return JUMP
	if bool(state.get("shooting", false)):
		return FOCUS
	if bool(state.get("running", false)):
		return RUN
	return NEUTRAL


## Running with a gap between the two speeds, so a soldier at the edge does not flicker between faces.
static func running_with_hysteresis(was_running: bool, speed: float) -> bool:
	return speed >= (RUN_SPEED_OFF if was_running else RUN_SPEED_ON)


## How much work a soldier's face gets at `distance` metres from the camera: {"detail": false} beyond the far
## limit (the face parts are not drawn at all, nobody can see them), otherwise how many seconds pass between
## face updates (0 = every frame). `low_quality` (phones, the LOW tier) halves the limits roughly.
const LOD_NEAR := 20.0
const LOD_MID := 45.0
const LOD_FAR := 70.0
const LOD_LOW_SCALE := 0.6
static func lod(distance: float, low_quality: bool, was_detail: bool = true) -> Dictionary:
	var scale := LOD_LOW_SCALE if low_quality else 1.0
	var far_limit := LOD_FAR * scale * (1.05 if was_detail else 0.95)
	if distance > far_limit:
		return {"detail": false, "interval": 0.0}
	if distance <= LOD_NEAR * scale:
		return {"detail": true, "interval": 0.0}
	if distance <= LOD_MID * scale:
		return {"detail": true, "interval": 1.0 / 20.0}
	return {"detail": true, "interval": 1.0 / 8.0}


## Where the eyes should look: a Vector2 for a fixed gaze, or null while the eyes wander.
static func fixed_gaze(expression: String):
	var gaze = GAZE.get(expression, "wander")
	return gaze if gaze is Vector2 else null


## A natural blink: the lid closes quickly (40 % of the time) and opens more slowly. phase 0..1 -> 0..1 closed.
static func blink_curve(phase: float) -> float:
	if phase <= 0.0 or phase >= 1.0:
		return 0.0
	if phase < 0.4:
		return smoothstep(0.0, 1.0, phase / 0.4)
	return 1.0 - smoothstep(0.0, 1.0, (phase - 0.4) / 0.6)


static func next_blink_delay(look: String, rng: RandomNumberGenerator) -> float:
	var range_seconds: Vector2 = personality(look).blink
	return rng.randf_range(range_seconds.x, range_seconds.y)


static func quirk_pulse(t: float) -> float:
	return clampf(minf(t / 0.2, (1.0 - t) / 0.3), 0.0, 1.0)


## The signature quirk at normalised time t (0..1): extra channel offsets, and possibly a forced gaze.
## Returns {"lid_right": 0..1 lid closure of the right eye, "brow_lift_left": metres, "tilt": rad, "smile": add,
## "lid_up": add, "gaze": Vector2 (key only when forced), "no_blink": bool, "double_blink": bool}.
static func quirk_offsets(quirk: String, t: float, side: float = 1.0) -> Dictionary:
	var result := {"lid_right": 0.0, "brow_lift_left": 0.0, "tilt": 0.0, "smile": 0.0, "lid_up": 0.0, "no_blink": false, "double_blink": false}
	t = clampf(t, 0.0, 1.0)
	match quirk:
		"wink":
			var pulse := quirk_pulse(t)
			result["lid_right"] = pulse
			result["smile"] = 0.4 * pulse
			result["tilt"] = 0.1 * pulse
		"double_blink":
			result["double_blink"] = true
		"brow_wiggle":
			result["brow_lift_left"] = 0.02 * maxf(0.0, sin(TAU * 2.0 * t))
			result["tilt"] = 0.15 * quirk_pulse(t)
			result["smile"] = 0.3 * quirk_pulse(t)
		"stare":
			result["no_blink"] = true
			result["gaze"] = Vector2.ZERO
		"eye_roll":
			var angle := PI * (1.0 - t)
			result["gaze"] = Vector2(cos(angle), sin(angle)) * 0.85
			result["lid_up"] = 0.25 * quirk_pulse(t)
		"side_glance":
			result["gaze"] = Vector2(side * 0.95, 0.0)
			result["lid_up"] = 0.15 * quirk_pulse(t)
	return result


## Vertices of the smile line (a triangle strip of 9 pairs): corners rise with smile > 0 and fall with
## smile < 0, `tilt` skews it (a smirk), `half_width` is half the mouth width in metres. Constant thickness.
static func smile_vertices(smile: float, half_width: float, tilt: float) -> PackedVector3Array:
	var points := 9
	var thickness := 0.0055
	var vertices := PackedVector3Array()
	for index in range(points):
		var x_norm := lerpf(-1.0, 1.0, float(index) / float(points - 1))
		var center_y := smile * 0.010 * x_norm * x_norm + tilt * x_norm * half_width
		var z := -0.5 * half_width * x_norm * x_norm * 0.35
		vertices.append(Vector3(x_norm * half_width, center_y + thickness * 0.5, z))
		vertices.append(Vector3(x_norm * half_width, center_y - thickness * 0.5, z))
	return vertices
