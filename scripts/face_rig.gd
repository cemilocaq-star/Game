extends RefCounted
## Moves the face parts of one built soldier (see soldier_builder._face): every channel of the pose follows its
## target on a slightly bouncy spring (so changes are smooth, with a little cartoon overshoot), eyelids give
## blinks, squints and angry/sad lids, the pupils glance around by themselves, and the look's signature quirk
## plays now and then. What to show comes from face_expression.gd; this file only animates and applies it.

const FACE := preload("res://scripts/face_expression.gd")

const SPRING_K := 260.0
const SPRING_C := 19.0
const GAZE_FOLLOW := 26.0
## How far (metres, before the look's eye size) a pupil can move inside the eye.
const PUPIL_REACH := Vector2(0.011, 0.012)
const EYE_RADIUS := 0.032
const EYE_HEIGHT_SCALE := 1.15
const LID_RADIUS := 0.0345
const SPRING_NAMES := ["brow_lift_L", "brow_lift_R", "brow_roll_L", "brow_roll_R", "lid_up_L", "lid_up_R", "lid_lo", "lid_slant", "wide", "pupil", "open", "mouth_w", "smile", "tilt"]

var look := "operator"
var expression := "neutral"
var rng := RandomNumberGenerator.new()
## Quality checks: no blinks, glances or quirks, so a render shows only the expression.
var freeze_idle := false
var gaze := Vector2.ZERO
var tongue_visible := false
var smile_rebuilds := 0

var _person: Dictionary = {}
var _parts: Dictionary = {}
var _rest: Dictionary = {}
var _x: Dictionary = {}
var _v: Dictionary = {}
var _ko := false
var _blink_phase := -1.0
var _blink_length := FACE.BLINK_SECONDS
var _until_blink := 3.0
var _second_blink_in := -1.0
var _until_gaze := 1.0
var _gaze_target := Vector2.ZERO
var _until_quirk := 8.0
var _quirk_time := -1.0
var _quirk_side := 1.0
var _smile_state := Vector3(99.0, 99.0, 99.0)
var _smile_mesh: ArrayMesh
var _last_offsets: Dictionary = {}
## Level of detail (see face_expression.gd lod): beyond the far limit nothing of the face is drawn or updated,
## in between it is updated every `_interval` seconds.
var _detail := true
var _interval := 0.0
var _accumulated := 0.0
var _last_pose: Dictionary = {}
var _last_gaze := Vector2(99.0, 99.0)
var _last_expression := ""
var _last_ko := false
var _last_blinking := false
## How many times the parts were actually moved (skipped while the face is settled) and how many updates ran.
var apply_count := 0
var update_count := 0
## Quality measurements only: apply every frame even when settled.
var always_apply := false


## Finds the face parts under `root` (a built soldier's skeleton) for the given look. False when it has no face.
func bind(root: Node, look_name: String = "operator") -> bool:
	look = look_name
	_person = FACE.personality(look)
	_parts.clear()
	_rest.clear()
	for suffix: String in ["L", "R"]:
		for pattern: String in ["FaceEye%s", "FaceRim%s", "FacePupil%s", "FaceLidUp%s", "FaceLidLo%s", "FaceBrow%s", "FaceX%s"]:
			_add_part(root, pattern % suffix)
	for part_name in ["FaceMouth", "FaceSmile", "FaceTongue"]:
		_add_part(root, part_name)
	rng.seed = hash(str(root.get_instance_id()) + look)
	var neutral := FACE.resolve(look, "neutral")
	_x = _targets(neutral, {})
	for spring_name in SPRING_NAMES:
		_v[spring_name] = 0.0
	_until_blink = rng.randf_range(0.5, 2.5)
	_until_gaze = rng.randf_range(0.5, 1.5)
	_until_quirk = rng.randf_range(3.0, 6.0)
	if _parts.has("FaceSmile"):
		_smile_mesh = ArrayMesh.new()
		(_parts["FaceSmile"] as MeshInstance3D).mesh = _smile_mesh
	_apply({"ko": 0.0, "tongue": 0.0})
	return _parts.has("FaceEyeL") or _parts.has("FaceBrowL")


func _add_part(root: Node, part_name: String) -> void:
	var node := root.find_child(part_name, true, false) as Node3D
	if node != null:
		_parts[part_name] = node
		_rest[part_name] = {"scale": node.scale, "position": node.position, "rotation": node.rotation}


func has_part(part_name: String) -> bool:
	return _parts.has(part_name)


func part(part_name: String) -> Node3D:
	return _parts.get(part_name)


## The current value of one spring channel (see SPRING_NAMES).
func channel(channel_name: String) -> float:
	return float(_x.get(channel_name, 0.0))


func blink_now(length: float = FACE.BLINK_SECONDS) -> void:
	_blink_phase = 0.0
	_blink_length = length


func is_blinking() -> bool:
	return _blink_phase >= 0.0


func current_quirk_time() -> float:
	return _quirk_time


## Starts the look's signature quirk right now (normally it comes by itself every few seconds).
func start_quirk() -> void:
	_quirk_time = 0.0
	_quirk_side = 1.0 if rng.randf() > 0.5 else -1.0
	if str(_person.quirk) == "double_blink":
		blink_now()
		_second_blink_in = 0.26


## Targets of every spring for a resolved pose plus the quirk offsets.
func _targets(pose: Dictionary, quirk: Dictionary) -> Dictionary:
	var right: Dictionary = _person.rest_right
	var lid_extra := float(quirk.get("lid_up", 0.0))
	var lid_up := float(pose.lid_up) + lid_extra
	return {
		"brow_lift_L": float(pose.brow_lift) + float(quirk.get("brow_lift_left", 0.0)),
		"brow_lift_R": float(pose.brow_lift) + float(right.get("brow_lift", 0.0)),
		"brow_roll_L": float(pose.brow_roll),
		"brow_roll_R": float(pose.brow_roll) + float(right.get("brow_roll", 0.0)),
		"lid_up_L": lid_up,
		"lid_up_R": maxf(lid_up, float(quirk.get("lid_right", 0.0))),
		"lid_lo": float(pose.lid_lo),
		"lid_slant": float(pose.lid_slant),
		"wide": float(pose.wide),
		"pupil": float(pose.pupil),
		"open": float(pose.open),
		"mouth_w": float(pose.mouth_w),
		"smile": float(pose.smile) + float(quirk.get("smile", 0.0)),
		"tilt": float(pose.tilt) + float(quirk.get("tilt", 0.0)),
	}


## Level of detail for the current camera distance. Far away the face parts are hidden (and cost nothing).
func set_lod(detail: bool, interval: float) -> void:
	_interval = interval
	if detail == _detail:
		return
	_detail = detail
	if detail:
		for part_name in _parts:
			(_parts[part_name] as Node3D).visible = true
		snap(expression)
	else:
		for part_name in _parts:
			(_parts[part_name] as Node3D).visible = false


func has_detail() -> bool:
	return _detail


## Jumps every spring straight to the pose of `new_expression` (no transition), e.g. after the face was hidden.
func snap(new_expression: String) -> void:
	expression = new_expression
	_pose_targets_reset(FACE.resolve(look, new_expression))
	_last_gaze = Vector2(99.0, 99.0)
	_apply(_last_pose)


func _pose_targets_reset(pose: Dictionary) -> void:
	_x = _targets(pose, {})
	for spring_name in SPRING_NAMES:
		_v[spring_name] = 0.0
	_last_pose = pose


## Moves the face toward `new_expression` and applies it. Call every frame.
func update(delta: float, new_expression: String) -> void:
	expression = new_expression
	if not _detail:
		return
	_accumulated += delta
	if _interval > 0.0 and _accumulated < _interval:
		return
	var dt := minf(_accumulated, 0.12)
	_accumulated = 0.0
	update_count += 1
	var pose := FACE.resolve(look, expression)
	var offsets := _update_quirk(dt)
	_update_gaze(dt, offsets)
	_update_blink(dt, offsets)
	var targets := _targets(pose, offsets)
	var steps := maxi(1, int(ceil(dt / (1.0 / 90.0))))
	var sub := dt / float(steps)
	for step in range(steps):
		for spring_name in SPRING_NAMES:
			var position := float(_x[spring_name])
			var velocity := float(_v[spring_name])
			velocity += (SPRING_K * (float(targets[spring_name]) - position) - SPRING_C * velocity) * sub
			_x[spring_name] = position + velocity * sub
			_v[spring_name] = velocity
	_last_pose = pose
	# Settled and nothing else moving: the parts are already where they should be.
	var activity := 0.0
	for spring_name in SPRING_NAMES:
		activity += absf(float(_v[spring_name])) + absf(float(targets[spring_name]) - float(_x[spring_name]))
	var ko := float(pose.get("ko", 0.0)) > 0.5
	if not always_apply and activity < 0.0004 and gaze.distance_to(_last_gaze) < 0.0005 and _blink_phase < 0.0 and not _last_blinking and expression == _last_expression and ko == _last_ko:
		return
	_last_gaze = gaze
	_last_expression = expression
	_last_ko = ko
	_last_blinking = _blink_phase >= 0.0
	apply_count += 1
	_apply(pose)


func _update_quirk(dt: float) -> Dictionary:
	if freeze_idle or expression != FACE.NEUTRAL:
		_quirk_time = -1.0
		_last_offsets = {}
		return {}
	var quirk := str(_person.quirk)
	if _quirk_time < 0.0:
		_until_quirk -= dt
		if _until_quirk <= 0.0:
			start_quirk()
			var interval: Vector2 = _person.quirk_interval
			_until_quirk = rng.randf_range(interval.x, interval.y)
		else:
			_last_offsets = {}
			return {}
	_quirk_time += dt
	var duration := float(FACE.QUIRK_SECONDS.get(quirk, 0.5))
	if _quirk_time >= duration:
		_quirk_time = -1.0
		if quirk == "stare":
			blink_now(0.5)
		_last_offsets = {}
		return {}
	_last_offsets = FACE.quirk_offsets(quirk, _quirk_time / duration, _quirk_side)
	return _last_offsets


func _update_gaze(dt: float, offsets: Dictionary) -> void:
	var fixed = FACE.fixed_gaze(expression)
	if offsets.has("gaze"):
		_gaze_target = offsets["gaze"]
	elif fixed != null:
		_gaze_target = fixed
	elif freeze_idle:
		_gaze_target = Vector2.ZERO
	else:
		_until_gaze -= dt
		if _until_gaze <= 0.0:
			var interval: Vector2 = _person.gaze_interval
			_until_gaze = rng.randf_range(interval.x, interval.y)
			var reach: Vector2 = _person.gaze_range
			var previous := _gaze_target
			if rng.randf() < 0.3:
				_gaze_target = Vector2.ZERO
			else:
				_gaze_target = Vector2(rng.randf_range(-reach.x, reach.x), rng.randf_range(-reach.y, reach.y))
			if previous.distance_to(_gaze_target) > 0.6 and rng.randf() < 0.35:
				blink_now()
	gaze += (_gaze_target - gaze) * (1.0 - exp(-GAZE_FOLLOW * dt))


func _update_blink(dt: float, offsets: Dictionary) -> void:
	var suppressed := freeze_idle or expression == FACE.DEAD or bool(offsets.get("no_blink", false))
	if _blink_phase >= 0.0:
		_blink_phase += dt / _blink_length
		if _blink_phase >= 1.0:
			_blink_phase = -1.0
	if _second_blink_in >= 0.0:
		_second_blink_in -= dt
		if _second_blink_in < 0.0 and _blink_phase < 0.0:
			blink_now()
	if suppressed:
		return
	if _blink_phase < 0.0:
		_until_blink -= dt
		if _until_blink <= 0.0:
			blink_now()
			_until_blink = FACE.next_blink_delay(look, rng)


func _blink_amount() -> float:
	return FACE.blink_curve(_blink_phase) if _blink_phase >= 0.0 else 0.0


func _apply(pose: Dictionary) -> void:
	_ko = float(pose.get("ko", 0.0)) > 0.5
	var mask: bool = bool(_person.mask)
	var eye_mul := float(_person.eye)
	var wide := channel("wide")
	var blink := 0.0 if _ko else _blink_amount()
	for suffix: String in ["L", "R"]:
		var inner_sign: float = -1.0 if suffix == "L" else 1.0
		var eye_name: String = "FaceEye" + suffix
		var eye_y := 0.0
		var eye_half_height := EYE_RADIUS * EYE_HEIGHT_SCALE * eye_mul * wide
		if _parts.has(eye_name):
			var eye: Node3D = _parts[eye_name]
			var eye_rest: Dictionary = _rest[eye_name]
			eye.scale = (eye_rest.scale as Vector3) * Vector3(wide, wide, 1.0)
			eye_y = (eye_rest.position as Vector3).y
		var rim_name: String = "FaceRim" + suffix
		if _parts.has(rim_name):
			(_parts[rim_name] as Node3D).scale = (_rest[rim_name].scale as Vector3) * Vector3(wide, wide, 1.0)
		var pupil_name: String = "FacePupil" + suffix
		if _parts.has(pupil_name):
			var pupil: Node3D = _parts[pupil_name]
			var pupil_rest: Dictionary = _rest[pupil_name]
			var pupil_scale := channel("pupil")
			pupil.visible = not _ko
			pupil.scale = (pupil_rest.scale as Vector3) * Vector3(pupil_scale, pupil_scale, 1.0)
			pupil.position = (pupil_rest.position as Vector3) + Vector3(gaze.x * PUPIL_REACH.x * eye_mul, gaze.y * PUPIL_REACH.y * eye_mul, 0.0)
		var lid_up := clampf(maxf(channel("lid_up_" + suffix), blink), 0.0, 1.0)
		if _ko:
			lid_up = 0.0
		_place_lid("FaceLidUp" + suffix, lid_up, eye_y + eye_half_height + 0.0015, eye_half_height, wide, eye_mul, true, -inner_sign * channel("lid_slant") * minf(1.0, lid_up * 3.0))
		var lid_lo := 0.0 if _ko else clampf(channel("lid_lo"), 0.0, 0.8)
		_place_lid("FaceLidLo" + suffix, lid_lo, eye_y - eye_half_height - 0.0015, eye_half_height, wide, eye_mul, false, 0.0)
		var cross_name: String = "FaceX" + suffix
		if _parts.has(cross_name):
			(_parts[cross_name] as Node3D).visible = _ko
		var brow_name: String = "FaceBrow" + suffix
		if _parts.has(brow_name):
			var brow: Node3D = _parts[brow_name]
			var brow_rest: Dictionary = _rest[brow_name]
			brow.position.y = (brow_rest.position as Vector3).y + channel("brow_lift_" + suffix)
			brow.rotation.z = (brow_rest.rotation as Vector3).z + inner_sign * channel("brow_roll_" + suffix)
	if mask:
		return
	var open := channel("open")
	var mouth_w := channel("mouth_w")
	if _parts.has("FaceMouth"):
		var mouth: Node3D = _parts["FaceMouth"]
		var mouth_rest: Dictionary = _rest["FaceMouth"]
		mouth.visible = open > 0.06
		mouth.scale = Vector3((mouth_rest.scale as Vector3).x * mouth_w, (mouth_rest.scale as Vector3).y * open * 2.3, (mouth_rest.scale as Vector3).z)
		mouth.position.y = (mouth_rest.position as Vector3).y - open * 0.003
		mouth.rotation.z = channel("tilt")
	tongue_visible = float(pose.get("tongue", 0.0)) > 0.5 and open > 0.45
	if _parts.has("FaceTongue"):
		var tongue: Node3D = _parts["FaceTongue"]
		var tongue_rest: Dictionary = _rest["FaceTongue"]
		tongue.visible = tongue_visible
		tongue.scale = (tongue_rest.scale as Vector3) * Vector3(mouth_w, 1.0, 1.0)
		tongue.position.y = (tongue_rest.position as Vector3).y - open * 0.006
	if _parts.has("FaceSmile"):
		var smile_node: MeshInstance3D = _parts["FaceSmile"]
		smile_node.visible = open < 0.35
		_rebuild_smile(channel("smile"), mouth_w, channel("tilt"))


func _place_lid(part_name: String, amount: float, edge_y: float, eye_half_height: float, wide: float, eye_mul: float, from_top: bool, slant: float) -> void:
	if not _parts.has(part_name):
		return
	var lid: Node3D = _parts[part_name]
	lid.visible = amount > 0.06
	if not lid.visible:
		return
	var lid_rest: Dictionary = _rest[part_name]
	var height := amount * (2.0 * eye_half_height + 0.003)
	var scale_y := height / (2.0 * LID_RADIUS)
	lid.scale = Vector3((lid_rest.scale as Vector3).x * wide, scale_y, (lid_rest.scale as Vector3).z)
	lid.position.y = edge_y - height * 0.5 if from_top else edge_y + height * 0.5
	lid.rotation.z = slant


func _rebuild_smile(smile: float, mouth_w: float, tilt: float) -> void:
	if _smile_mesh == null:
		return
	if absf(smile - _smile_state.x) < 0.004 and absf(mouth_w - _smile_state.y) < 0.004 and absf(tilt - _smile_state.z) < 0.004:
		return
	_smile_state = Vector3(smile, mouth_w, tilt)
	smile_rebuilds += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var vertices := FACE.smile_vertices(smile, 0.03 * mouth_w, tilt)
	var normals := PackedVector3Array()
	for index in range(vertices.size()):
		normals.append(Vector3(0.0, 0.0, 1.0))
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	_smile_mesh.clear_surfaces()
	_smile_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	var smile_node: MeshInstance3D = _parts["FaceSmile"]
	if smile_node.material_override != null:
		_smile_mesh.surface_set_material(0, smile_node.material_override)
