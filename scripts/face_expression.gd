extends RefCounted
## Funny, readable faces for the low-poly soldiers: googly eyes, brows and a mouth that change with what is
## happening (hurt, cheering, aiming, knocked out) and blink now and then. The look of every expression is plain
## data (pose), the choice of expression is a pure function (choose) and the Controller only moves the named
## face parts of a built soldier, so each part can be tested without a screen.

const NEUTRAL := "neutral"
const HURT := "hurt"
const CHEER := "cheer"
const FOCUS := "focus"
const SAD := "sad"
const DEAD := "dead"
const ALL := [NEUTRAL, HURT, CHEER, FOCUS, SAD, DEAD]

## How long a hurt face stays after taking damage, in seconds.
const HURT_SECONDS := 0.7
const BLINK_SECONDS := 0.12
const FOLLOW_SPEED := 18.0

## Per expression: brow_lift (m, up), brow_roll (rad; positive = inner ends up = worried, negative = angry),
## mouth (x, y scale of the mouth), eyes (how open the eyes are, 0..1.15), pupil (pupil scale).
const POSES := {
	NEUTRAL: {"brow_lift": 0.0, "brow_roll": 0.0, "mouth": Vector2(1.0, 1.0), "eyes": 1.0, "pupil": 1.0},
	HURT: {"brow_lift": 0.012, "brow_roll": 0.5, "mouth": Vector2(0.65, 2.4), "eyes": 0.5, "pupil": 0.7},
	CHEER: {"brow_lift": 0.008, "brow_roll": 0.15, "mouth": Vector2(1.45, 2.2), "eyes": 0.7, "pupil": 1.1},
	FOCUS: {"brow_lift": -0.008, "brow_roll": -0.5, "mouth": Vector2(0.8, 0.45), "eyes": 0.78, "pupil": 0.9},
	SAD: {"brow_lift": 0.01, "brow_roll": 0.55, "mouth": Vector2(0.85, 0.4), "eyes": 0.85, "pupil": 0.85},
	DEAD: {"brow_lift": 0.0, "brow_roll": 0.4, "mouth": Vector2(0.55, 1.6), "eyes": 0.1, "pupil": 0.6},
}



static func pose(expression: String) -> Dictionary:
	return POSES.get(expression, POSES[NEUTRAL])


## What the face should show. Knocked out wins over everything, then a fresh hit, then the result pose / emote
## (cheering or sulking), then shooting.
static func choose(dead: bool, hurt_left: float, cheering: bool, sulking: bool, shooting: bool) -> String:
	if dead:
		return DEAD
	if hurt_left > 0.0:
		return HURT
	if sulking:
		return SAD
	if cheering:
		return CHEER
	if shooting:
		return FOCUS
	return NEUTRAL


## Seconds until the next blink: always between 2 and 5.
static func next_blink_delay(rng: RandomNumberGenerator) -> float:
	return rng.randf_range(2.0, 5.0)


class Controller extends RefCounted:
	var rng := RandomNumberGenerator.new()
	var expression := "neutral"
	var _parts: Dictionary = {}
	var _rest: Dictionary = {}
	var _current := {"brow_lift": 0.0, "brow_roll": 0.0, "mouth_x": 1.0, "mouth_y": 1.0, "eyes": 1.0, "pupil": 1.0}
	var _blink_left := 0.0
	var _until_blink := 3.0

	## Looks the face parts up under `root` (a built soldier's skeleton). Returns false when it has no face.
	func bind(root: Node) -> bool:
		_parts.clear()
		_rest.clear()
		for suffix in ["L", "R"]:
			for pattern in ["FaceEye%s", "FacePupil%s", "FaceBrow%s"]:
				var part_name: String = pattern % suffix
				_add_part(root, part_name)
		_add_part(root, "FaceMouth")
		rng.seed = hash(str(root.get_instance_id()))
		_until_blink = rng.randf_range(2.0, 5.0)
		return _parts.has("FaceMouth") or _parts.has("FaceEyeL")

	func _add_part(root: Node, part_name: String) -> void:
		var node := root.find_child(part_name, true, false) as Node3D
		if node != null:
			_parts[part_name] = node
			_rest[part_name] = {"scale": node.scale, "position": node.position, "rotation": node.rotation}

	func has_part(part_name: String) -> bool:
		return _parts.has(part_name)

	func blink_now() -> void:
		_blink_left = BLINK_SECONDS

	func is_blinking() -> bool:
		return _blink_left > 0.0

	## Moves the face toward `new_expression` (smoothly) and applies it. Call every frame.
	func update(delta: float, new_expression: String) -> void:
		expression = new_expression
		var target: Dictionary = POSES.get(new_expression, POSES["neutral"])
		var follow := 1.0 - exp(-FOLLOW_SPEED * delta)
		_current.brow_lift = lerpf(_current.brow_lift, target.brow_lift, follow)
		_current.brow_roll = lerpf(_current.brow_roll, target.brow_roll, follow)
		_current.mouth_x = lerpf(_current.mouth_x, (target.mouth as Vector2).x, follow)
		_current.mouth_y = lerpf(_current.mouth_y, (target.mouth as Vector2).y, follow)
		_current.eyes = lerpf(_current.eyes, target.eyes, follow)
		_current.pupil = lerpf(_current.pupil, target.pupil, follow)
		if _blink_left > 0.0:
			_blink_left = maxf(0.0, _blink_left - delta)
		elif new_expression != "dead":
			_until_blink -= delta
			if _until_blink <= 0.0:
				_blink_left = BLINK_SECONDS
				_until_blink = rng.randf_range(2.0, 5.0)
		_apply()

	func _apply() -> void:
		var eyes: float = _current.eyes
		if _blink_left > 0.0:
			eyes = minf(eyes, 0.08)
		for suffix in ["L", "R"]:
			# The soldier is turned half a circle, so the left brow (x > 0 in the model) tilts the other way on screen.
			var side := -1.0 if suffix == "L" else 1.0
			_set_scale_y("FaceEye" + suffix, eyes)
			_set_scale_y("FacePupil" + suffix, eyes)
			var pupil_name: String = "FacePupil" + suffix
			if _parts.has(pupil_name):
				var pupil_scale: Vector3 = _parts[pupil_name].scale
				pupil_scale.x = _rest[pupil_name].scale.x * _current.pupil
				_parts[pupil_name].scale = pupil_scale
			var brow_name: String = "FaceBrow" + suffix
			if _parts.has(brow_name):
				var brow: Node3D = _parts[brow_name]
				brow.position.y = _rest[brow_name].position.y + _current.brow_lift
				brow.rotation.z = _rest[brow_name].rotation.z + side * _current.brow_roll
		if _parts.has("FaceMouth"):
			var mouth: Node3D = _parts["FaceMouth"]
			var rest_scale: Vector3 = _rest["FaceMouth"].scale
			mouth.scale = Vector3(rest_scale.x * _current.mouth_x, rest_scale.y * _current.mouth_y, rest_scale.z)

	func _set_scale_y(part_name: String, factor: float) -> void:
		if _parts.has(part_name):
			var node: Node3D = _parts[part_name]
			var rest_scale: Vector3 = _rest[part_name].scale
			node.scale = Vector3(node.scale.x, rest_scale.y * maxf(factor, 0.02), rest_scale.z)

