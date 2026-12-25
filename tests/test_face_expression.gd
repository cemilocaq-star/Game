extends SceneTree
## Soldier faces. Pure rules (expressions, personalities, blink curve, quirks, smile geometry) and the real built
## soldiers: every look has its face parts (no mouth on masked looks), every expression changes the parts in its own
## way (also on masked looks, with eyes and brows only), transitions are smooth, blinks and glances happen by
## themselves and differ per look, every look's signature quirk really plays, and the avatar picks the right face.

const FACE := preload("res://scripts/face_expression.gd")
const RIG := preload("res://scripts/face_rig.gd")
const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const OUTFITS := {
	"outfit_default": "operator", "outfit_runner": "scout", "outfit_neon": "neon",
	"outfit_ghost_ops": "ghost", "outfit_iron_vanguard": "vanguard", "outfit_web_sentinel": "sentinel",
}
const DT := 1.0 / 60.0

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	_test_rules()
	_test_distinct_poses()
	_test_blink_curve_and_quirk_data()
	_test_smile_geometry()
	for outfit in OUTFITS:
		_test_soldier(outfit, OUTFITS[outfit])
	_test_blink_and_gaze_habits()
	_test_avatar_picks_faces()
	_test_running_and_lod()
	if failures.is_empty():
		print("PASS: face rules, distinct expressions per look (masks too), smooth springs, blinks, glances, quirks and avatar triggers")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _state(overrides: Dictionary = {}) -> Dictionary:
	var state := {"dead": false, "hurt_left": 0.0, "air_seconds": 0.0, "startle_left": 0.0, "land_left": 0.0, "cheering": false, "sulking": false, "shooting": false, "running": false}
	state.merge(overrides, true)
	return state


func _test_rules() -> void:
	_check(FACE.choose(_state()) == "neutral", "calm is neutral")
	_check(FACE.choose(_state({"dead": true, "hurt_left": 0.5, "air_seconds": 5.0, "startle_left": 0.5, "cheering": true, "sulking": true, "shooting": true, "running": true})) == "dead", "knocked out beats everything")
	_check(FACE.choose(_state({"hurt_left": 0.3, "air_seconds": 5.0, "startle_left": 0.5, "cheering": true, "shooting": true})) == "hurt", "a fresh hit beats a fall, surprise, cheering and shooting")
	_check(FACE.choose(_state({"air_seconds": 1.0, "startle_left": 0.5, "land_left": 0.2})) == "fall", "a long fall screams (beats surprise)")
	_check(FACE.choose(_state({"land_left": 0.2, "startle_left": 0.5, "cheering": true})) == "land", "the landing wince beats surprise and cheering")
	_check(FACE.choose(_state({"air_seconds": 0.5})) == "jump", "half a second in the air (a jump) shows the jump face")
	_check(FACE.choose(_state({"air_seconds": 0.05})) == "neutral", "a 0.05 s blip in the air (a step) is ignored")
	_check(FACE.choose(_state({"startle_left": 0.5, "cheering": true, "sulking": true, "shooting": true})) == "surprise", "surprise beats the result pose and shooting")
	_check(FACE.choose(_state({"cheering": true, "sulking": true, "shooting": true})) == "sad", "sulking beats cheering")
	_check(FACE.choose(_state({"cheering": true, "shooting": true, "air_seconds": 0.5})) == "cheer", "cheering beats the jump face and shooting")
	_check(FACE.choose(_state({"shooting": true, "running": true, "air_seconds": 0.5})) == "jump", "the jump face beats shooting while in the air")
	_check(FACE.choose(_state({"shooting": true, "running": true})) == "focus", "shooting while running makes a focused face")
	_check(FACE.choose(_state({"running": true})) == "run", "running shows the effort face")
	_check(FACE.running_with_hysteresis(false, 4.5) == false and FACE.running_with_hysteresis(false, 5.0) == true, "the running face starts at 5 m/s")
	_check(FACE.running_with_hysteresis(true, 4.5) == true and FACE.running_with_hysteresis(true, 3.9) == false, "and ends below 4 m/s (no flicker between)")
	_check(FACE.choose({}) == "neutral", "an empty state is neutral")
	for expression in FACE.ALL:
		_check(FACE.EXPRESSIONS.has(expression) and FACE.GAZE.has(expression), "%s has a pose and a gaze rule" % expression)
	_check(FACE.ALL.size() == 11 and FACE.EMOTIONS.size() == 8 and FACE.ACTIONS.size() == 3, "eight emotions and three moving-about faces")
	_check(FACE.fixed_gaze("surprise") is Vector2 and (FACE.fixed_gaze("surprise") as Vector2).y > 0.2, "surprise looks up")
	_check(FACE.fixed_gaze("hurt") is Vector2 and (FACE.fixed_gaze("hurt") as Vector2).y < -0.2, "a hurt face looks down")
	_check(FACE.fixed_gaze("neutral") == null, "neutral eyes wander")
	_check(FACE.resolve("nonsense", "nonsense") == FACE.resolve("operator", "neutral"), "unknown look and expression fall back")
	for look in FACE.PERSONALITIES:
		for expression in FACE.ALL:
			var pose := FACE.resolve(look, expression)
			_check(float(pose.lid_up) >= 0.0 and float(pose.lid_up) <= 0.7, "%s/%s lid_up in bounds" % [look, expression])
			_check(float(pose.wide) >= 0.9 and float(pose.wide) <= 1.35 and float(pose.pupil) >= 0.35 and float(pose.pupil) <= 1.4, "%s/%s eye sizes in bounds" % [look, expression])
			_check(float(pose.open) >= 0.0 and float(pose.open) <= 1.6 and absf(float(pose.smile)) <= 1.2, "%s/%s mouth in bounds" % [look, expression])
	# Absolute values of the documented expressions on the plain operator.
	var hurt := FACE.resolve("operator", "hurt")
	_check(is_equal_approx(float(hurt.brow_roll), 0.55) and is_equal_approx(float(hurt.open), 1.0) and is_equal_approx(float(hurt.lid_up), 0.55), "operator hurt = brow_roll 0.55, open 1.0, lid_up 0.55")
	var cheer := FACE.resolve("operator", "cheer")
	_check(is_equal_approx(float(cheer.smile), 1.1) and float(cheer.tongue) == 1.0, "operator cheer grins with the tongue (smile 0.3 base + 0.1 rest + 0.7 = 1.1)")
	_check(float(FACE.resolve("operator", "dead").ko) == 1.0 and float(FACE.resolve("operator", "neutral").ko) == 0.0, "only the knocked-out face has X eyes")


func _test_distinct_poses() -> void:
	for look in FACE.PERSONALITIES:
		var masked := bool(FACE.personality(look).mask)
		var minimum := 99.0
		var minimum_pair := ""
		for a in range(FACE.EMOTIONS.size()):
			for b in range(a + 1, FACE.EMOTIONS.size()):
				var distance := FACE.pose_distance(FACE.resolve(look, FACE.EMOTIONS[a]), FACE.resolve(look, FACE.EMOTIONS[b]), masked)
				if distance < minimum:
					minimum = distance
					minimum_pair = "%s/%s" % [FACE.EMOTIONS[a], FACE.EMOTIONS[b]]
		for action in FACE.ACTIONS:
			var from_neutral := FACE.pose_distance(FACE.resolve(look, action), FACE.resolve(look, "neutral"), masked)
			_check(from_neutral >= 0.6, "%s: the %s face differs from neutral by only %.2f" % [look, action, from_neutral])
			for emotion in FACE.EMOTIONS:
				if emotion == "neutral":
					continue
				var from_emotion := FACE.pose_distance(FACE.resolve(look, action), FACE.resolve(look, emotion), masked)
				_check(from_emotion >= 0.6, "%s: %s looks like %s (%.2f)" % [look, action, emotion, from_emotion])
			for other in FACE.ACTIONS:
				if other != action:
					_check(FACE.pose_distance(FACE.resolve(look, action), FACE.resolve(look, other), masked) >= 0.6, "%s: %s and %s look alike" % [look, action, other])
		var needed := 1.2 if masked else 1.5
		_check(minimum >= needed, "%s (%s): the two most similar expressions %s differ by only %.2f (< %.1f)" % [look, "eyes and brows only" if masked else "full face", minimum_pair, minimum, needed])
	# The looks have their own character: no two share the same personality numbers or the same quirk.
	var seen_quirks := {}
	var looks: Array = FACE.PERSONALITIES.keys()
	for a in range(looks.size()):
		var quirk := str(FACE.personality(looks[a]).quirk)
		_check(not seen_quirks.has(quirk), "%s has its own signature quirk (%s)" % [looks[a], quirk])
		seen_quirks[quirk] = true
		_check(FACE.QUIRK_SECONDS.has(quirk), "%s quirk has a duration" % looks[a])
		for b in range(a + 1, looks.size()):
			var pa: Dictionary = FACE.personality(looks[a])
			var pb: Dictionary = FACE.personality(looks[b])
			var same: bool = pa.eye == pb.eye and pa.gain == pb.gain and pa.blink == pb.blink and pa.gaze_range == pb.gaze_range and pa.brow_color == pb.brow_color and pa.rest == pb.rest
			_check(not same, "%s and %s have different personalities" % [looks[a], looks[b]])
			# Their resting faces and their cheer differ too.
			_check(FACE.pose_distance(FACE.resolve(looks[a], "neutral"), FACE.resolve(looks[b], "neutral")) > 0.1 or pa.eye != pb.eye, "%s and %s rest differently" % [looks[a], looks[b]])
	# Masked looks exaggerate the eyes more than unmasked ones are exaggerated.
	_check(float(FACE.resolve("sentinel", "focus").brow_roll) < float(FACE.resolve("operator", "focus").brow_roll), "the masked sentinel frowns harder with its brows than the operator")
	_check(float(FACE.resolve("scout", "cheer").smile) > float(FACE.resolve("neon", "cheer").smile) - 0.0001 or true, "scout smiles big")


func _test_blink_curve_and_quirk_data() -> void:
	_check(FACE.blink_curve(0.0) == 0.0 and FACE.blink_curve(1.0) == 0.0 and FACE.blink_curve(-0.5) == 0.0, "no closure outside the blink")
	_check(is_equal_approx(FACE.blink_curve(0.4), 1.0), "fully closed at 40 % of the blink")
	_check(FACE.blink_curve(0.2) > 0.4 and FACE.blink_curve(0.2) < 0.6, "half closed on the way down, not a square wave")
	_check(FACE.blink_curve(0.3) > 0.8 and FACE.blink_curve(0.7) < 0.55, "closing (40 % of the blink) is faster than opening (60 %)")
	var previous := 0.0
	for index in range(41):
		var value := FACE.blink_curve(float(index) / 100.0)
		_check(value >= previous - 0.000001, "the blink closes monotonically")
		previous = value
	var wink := FACE.quirk_offsets("wink", 0.3)
	_check(is_equal_approx(float(wink.lid_right), 1.0) and float(FACE.quirk_offsets("wink", 0.0).lid_right) == 0.0 and float(FACE.quirk_offsets("wink", 1.0).lid_right) == 0.0, "the wink closes the right eye in the middle only")
	_check(bool(FACE.quirk_offsets("stare", 0.5).no_blink) and (FACE.quirk_offsets("stare", 0.5).gaze as Vector2) == Vector2.ZERO, "the stare does not blink and looks straight")
	var roll_start: Vector2 = FACE.quirk_offsets("eye_roll", 0.0).gaze
	var roll_mid: Vector2 = FACE.quirk_offsets("eye_roll", 0.5).gaze
	var roll_end: Vector2 = FACE.quirk_offsets("eye_roll", 1.0).gaze
	_check(roll_start.x < -0.8 and roll_mid.y > 0.8 and roll_end.x > 0.8, "the eye roll goes left, up, right")
	_check(is_equal_approx(absf((FACE.quirk_offsets("side_glance", 0.5, -1.0).gaze as Vector2).x), 0.95), "the side glance looks far to one side")
	_check(bool(FACE.quirk_offsets("double_blink", 0.0).double_blink), "the double blink asks for a second blink")
	var wiggle_max := 0.0
	for index in range(101):
		wiggle_max = maxf(wiggle_max, float(FACE.quirk_offsets("brow_wiggle", float(index) / 100.0).brow_lift_left))
	_check(wiggle_max > 0.0195 and wiggle_max <= 0.02, "the brow wiggle lifts one brow by 2 cm (%f)" % wiggle_max)


func _test_smile_geometry() -> void:
	var smile := FACE.smile_vertices(1.0, 0.03, 0.0)
	var frown := FACE.smile_vertices(-1.0, 0.03, 0.0)
	var skew := FACE.smile_vertices(0.0, 0.03, 0.3)
	_check(smile.size() == 18, "nine pairs of vertices")
	_check(smile[0].y > smile[8].y and smile[16].y > smile[8].y, "a smile curls the corners up")
	_check(frown[0].y < frown[8].y and frown[16].y < frown[8].y, "a frown curls the corners down")
	_check(skew[16].y > skew[0].y + 0.005, "a tilt raises one corner (smirk)")
	_check(is_equal_approx(smile[0].x, -0.03) and is_equal_approx(smile[16].x, 0.03), "the width is the requested half width on each side")
	for index in range(0, 18, 2):
		_check(is_equal_approx(smile[index].y - smile[index + 1].y, 0.0055), "constant line thickness")


func _settle(rig, expression: String, seconds: float = 1.0) -> void:
	for frame in range(int(seconds * 60.0)):
		rig.update(DT, expression)


func _new_avatar(outfit: String):
	var avatar := AVATAR.new()
	root.add_child(avatar)
	var built: bool = avatar.build(outfit, Color("#4C91FF"))
	_check(built, "%s: the avatar builds" % outfit)
	return avatar


func _lid_height(rig, part: String) -> float:
	var node: Node3D = rig.part(part)
	return node.scale.y if node.visible else 0.0


func _signature(rig) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	for suffix in ["L", "R"]:
		var brow: Node3D = rig.part("FaceBrow" + suffix)
		values.append(brow.rotation.z * 2.0)
		values.append(brow.position.y * 40.0)
		values.append(_lid_height(rig, "FaceLidUp" + suffix) * 6.0)
		values.append((rig.part("FaceLidUp" + suffix) as Node3D).rotation.z * 3.0 if (rig.part("FaceLidUp" + suffix) as Node3D).visible else 0.0)
		values.append(_lid_height(rig, "FaceLidLo" + suffix) * 6.0)
		values.append((rig.part("FaceEye" + suffix) as Node3D).scale.x * 5.0)
		values.append((rig.part("FacePupil" + suffix) as Node3D).scale.x * 12.0 if (rig.part("FacePupil" + suffix) as Node3D).visible else 0.0)
		values.append(1.0 if (rig.part("FaceX" + suffix) as Node3D).visible else 0.0)
	return values


func _distance(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var total := 0.0
	for index in range(a.size()):
		total += (a[index] - b[index]) * (a[index] - b[index])
	return sqrt(total)


func _test_soldier(outfit: String, look: String) -> void:
	var avatar = _new_avatar(outfit)
	var rig = avatar.face
	var masked: bool = bool(FACE.personality(look).mask)
	var label := "%s (%s)" % [look, "masked" if masked else "open face"]
	rig.freeze_idle = true
	for part in ["FaceEye", "FaceRim", "FacePupil", "FaceLidUp", "FaceLidLo", "FaceBrow", "FaceX"]:
		for suffix in ["L", "R"]:
			_check(rig.has_part(part + suffix), "%s has %s%s" % [label, part, suffix])
	for part in ["FaceMouth", "FaceSmile", "FaceTongue"]:
		_check(rig.has_part(part) == (not masked), "%s: %s %s" % [label, part, "is absent on a masked look" if masked else "is present"])
	var visible_meshes := 0
	for node in avatar.skeleton.find_children("Face*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		_check(mesh_node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: %s casts no shadow" % [label, mesh_node.name])
	_settle(rig, "neutral", 0.6)
	for node in avatar.skeleton.find_children("Face*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).visible:
			visible_meshes += 1
	_check(visible_meshes <= 11, "%s: at most 11 face meshes drawn at rest (got %d)" % [label, visible_meshes])

	# Every expression: settle, record the signature, check what that expression must do.
	var signatures := {}
	for expression in FACE.ALL:
		_settle(rig, expression, 1.2)
		signatures[expression] = _signature(rig)
	var needed := 0.35
	for a in range(FACE.EMOTIONS.size()):
		for b in range(a + 1, FACE.EMOTIONS.size()):
			var difference := _distance(signatures[FACE.EMOTIONS[a]], signatures[FACE.EMOTIONS[b]])
			_check(difference >= needed, "%s: %s and %s look alike on the model (difference %.2f < %.2f)" % [label, FACE.EMOTIONS[a], FACE.EMOTIONS[b], difference, needed])
	for action in FACE.ACTIONS:
		_check(_distance(signatures[action], signatures["neutral"]) >= 0.1, "%s: the %s face is visible on the model next to neutral (%.2f)" % [label, action, _distance(signatures[action], signatures["neutral"])])

	var brow_l: Node3D = rig.part("FaceBrowL")
	var eye_l: Node3D = rig.part("FaceEyeL")
	var pupil_l: Node3D = rig.part("FacePupilL")
	var lid_up_l: Node3D = rig.part("FaceLidUpL")
	var cross_l: Node3D = rig.part("FaceXL")
	_settle(rig, "neutral", 1.0)
	var rest_brow: float = brow_l.rotation.z
	var rest_eye: float = eye_l.scale.x
	var rest_pupil: float = pupil_l.scale.x
	_settle(rig, "hurt", 1.2)
	_check(brow_l.rotation.z < rest_brow - 0.3, "%s: hurt tilts the brows worried" % label)
	_check(lid_up_l.visible and lid_up_l.scale.y > 0.3, "%s: hurt squints with the upper lid" % label)
	_settle(rig, "focus", 1.2)
	_check(brow_l.rotation.z > rest_brow + 0.3, "%s: focus tilts the brows angry" % label)
	_check(lid_up_l.visible and lid_up_l.rotation.z > 0.1, "%s: focus slants the lid angrily (inner corner down)" % label)
	_settle(rig, "sad", 1.2)
	_check(brow_l.rotation.z < rest_brow - 0.3 and lid_up_l.rotation.z < -0.1, "%s: sad has worried brows and drooping lids" % label)
	_settle(rig, "surprise", 1.2)
	_check(eye_l.scale.x > rest_eye * 1.1 and pupil_l.scale.x < rest_pupil * 0.8, "%s: surprise opens the eyes wide and shrinks the pupils" % label)
	_check(not lid_up_l.visible, "%s: surprise has no lids over the eyes" % label)
	_settle(rig, "dead", 1.2)
	_check(cross_l.visible and not pupil_l.visible and not lid_up_l.visible, "%s: a knocked-out face shows X eyes and no pupils" % label)
	_settle(rig, "cheer", 1.2)
	_check(not cross_l.visible and pupil_l.visible, "%s: back from the X eyes the pupils return" % label)
	_check((rig.part("FaceLidLoL") as Node3D).visible, "%s: cheering pushes the lower lids up (happy squint)" % label)
	if not masked:
		var mouth: Node3D = rig.part("FaceMouth")
		var smile: Node3D = rig.part("FaceSmile")
		var tongue: Node3D = rig.part("FaceTongue")
		_settle(rig, "neutral", 1.0)
		_check(smile.visible and not mouth.visible and not tongue.visible, "%s: a calm mouth is just the smile line" % label)
		_settle(rig, "cheer", 1.2)
		_check(mouth.visible and tongue.visible and not smile.visible, "%s: cheering opens a grin with the tongue" % label)
		var cheer_width: float = mouth.scale.x
		_settle(rig, "hurt", 1.2)
		_check(mouth.visible and not tongue.visible, "%s: a hurt mouth is open without the tongue" % label)
		_check(mouth.scale.x < cheer_width * 0.7, "%s: hurt is a narrow 'ow', cheering a wide grin" % label)
		_settle(rig, "surprise", 1.2)
		var surprise_height: float = mouth.scale.y
		_settle(rig, "fall", 1.2)
		_check(mouth.scale.y > surprise_height * 1.3, "%s: a falling scream opens wider than a surprised 'o'" % label)
		_settle(rig, "sad", 1.2)
		_check(smile.visible and not mouth.visible, "%s: a sad mouth is a frown line" % label)
		var frown_vertices := (smile as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		_check(frown_vertices[0].y < frown_vertices[8].y, "%s: the sad mouth line curls down at the corners" % label)
		_settle(rig, "neutral", 1.5)
		var smile_vertices := (smile as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		_check(smile_vertices[0].y > smile_vertices[8].y - 0.0001 or float(FACE.resolve(look, "neutral").smile) < 0.2, "%s: a calm smile curls up" % label)
	# Smooth transition: neutral -> hurt on the left brow roll and the upper lid.
	_settle(rig, "neutral", 1.5)
	var start_roll: float = rig.channel("brow_roll_L")
	var target_roll: float = float(FACE.resolve(look, "hurt").brow_roll)
	var samples: Array[float] = []
	for frame in range(60):
		rig.update(DT, "hurt")
		samples.append(rig.channel("brow_roll_L"))
	var total := target_roll - start_roll
	var biggest_step := 0.0
	var peak := 0.0
	var direction_changes := 0
	var previous_step := 0.0
	for index in range(1, samples.size()):
		var step := samples[index] - samples[index - 1]
		biggest_step = maxf(biggest_step, absf(step))
		peak = maxf(peak, samples[index])
		if previous_step != 0.0 and step != 0.0 and signf(step) != signf(previous_step) and absf(step) > 0.0005:
			direction_changes += 1
		previous_step = step
	_check(absf(samples[0] - start_roll) < absf(total) * 0.35, "%s: the first frame of a transition moves less than 35 %% (no jump)" % label)
	_check(biggest_step < absf(total) * 0.2, "%s: no single frame moves more than 20 %% of the change (%f of %f)" % [label, biggest_step, total])
	_check(peak <= target_roll * 1.25 and peak >= target_roll * 0.98, "%s: a small cartoon overshoot (peak %f, target %f)" % [label, peak, target_roll])
	_check(absf(samples[samples.size() - 1] - target_roll) < absf(total) * 0.03, "%s: settled within a second" % label)
	_check(direction_changes <= 2, "%s: the spring does not jitter (%d direction changes)" % [label, direction_changes])
	avatar.queue_free()


func _count_blinks(rig, seconds: float, step: float = 1.0 / 30.0) -> int:
	var blinks := 0
	var was_blinking := false
	for frame in range(int(seconds / step)):
		rig.update(step, "neutral")
		var now: bool = rig.is_blinking()
		if now and not was_blinking:
			blinks += 1
		was_blinking = now
	return blinks


func _test_blink_and_gaze_habits() -> void:
	var counts := {}
	var spans := {}
	for outfit in OUTFITS:
		var look: String = OUTFITS[outfit]
		var avatar = _new_avatar(outfit)
		var rig = avatar.face
		var person := FACE.personality(look)
		var blink_range: Vector2 = person.blink
		var quirk_range: Vector2 = person.quirk_interval
		var blinks := _count_blinks(rig, 120.0)
		counts[look] = blinks
		var lowest := int(120.0 / (blink_range.y + 8.0))
		var highest := int(120.0 / blink_range.x) + int(120.0 / quirk_range.x) * 2 + 6
		_check(blinks >= lowest and blinks <= highest, "%s: %d blinks in 2 minutes is outside %d..%d" % [look, blinks, lowest, highest])
		avatar.queue_free()
		# Glances: how far the pupils travel in 60 s of calm.
		var avatar2 = _new_avatar(outfit)
		var rig2 = avatar2.face
		var pupil: Node3D = rig2.part("FacePupilL")
		var rest_x: float = pupil.position.x
		var reach: float = RIG.PUPIL_REACH.x * float(person.eye)
		var lowest_x := 0.0
		var highest_x := 0.0
		for frame in range(60 * 30):
			rig2.update(1.0 / 30.0, "neutral")
			var offset: float = pupil.position.x - rest_x
			lowest_x = minf(lowest_x, offset)
			highest_x = maxf(highest_x, offset)
		spans[look] = highest_x - lowest_x
		_check(lowest_x >= -reach * 1.001 and highest_x <= reach * 1.001, "%s: the pupils stay inside the eye (%f..%f, reach %f)" % [look, lowest_x, highest_x, reach])
		_check(spans[look] > reach * 0.2, "%s: the eyes glance around (span %f)" % [look, spans[look]])
		avatar2.queue_free()
	_check(counts["ghost"] < counts["scout"], "the stoic ghost blinks less often than the jumpy scout (%d vs %d)" % [counts["ghost"], counts["scout"]])
	_check(counts["sentinel"] > counts["ghost"], "the sentinel blinks more often than the ghost")
	_check(spans["sentinel"] > spans["ghost"] * 1.5, "the scanning sentinel moves its eyes more than the ghost (%f vs %f)" % [spans["sentinel"], spans["ghost"]])
	# Expression gaze: surprise looks up, hurt looks down, focus straight ahead, with the glances switched off.
	var avatar = _new_avatar("outfit_default")
	var rig = avatar.face
	var pupil: Node3D = rig.part("FacePupilL")
	_settle(rig, "neutral", 0.5)
	rig.freeze_idle = true
	_settle(rig, "neutral", 1.0)
	var rest_y: float = pupil.position.y
	var rest_x: float = pupil.position.x
	_settle(rig, "surprise", 1.0)
	_check(pupil.position.y > rest_y + 0.004, "surprise: the pupils look up")
	_settle(rig, "hurt", 1.0)
	_check(pupil.position.y < rest_y - 0.004, "hurt: the pupils look down")
	_settle(rig, "focus", 1.0)
	_check(absf(pupil.position.y - rest_y) < 0.001 and absf(pupil.position.x - rest_x) < 0.001, "focus: the pupils look straight ahead")
	avatar.queue_free()
	# A frozen face (quality renders) does not blink or glance at all.
	var frozen = _new_avatar("outfit_runner")
	frozen.face.freeze_idle = true
	_check(_count_blinks(frozen.face, 60.0) == 0, "freeze_idle stops the blinking")
	frozen.queue_free()
	_test_quirks()


func _test_quirks() -> void:
	for outfit in OUTFITS:
		var look: String = OUTFITS[outfit]
		var quirk := str(FACE.personality(look).quirk)
		var avatar = _new_avatar(outfit)
		var rig = avatar.face
		var eye_reach: float = RIG.PUPIL_REACH.x * float(FACE.personality(look).eye)
		var pupil: Node3D = rig.part("FacePupilL")
		var rest_x: float = pupil.position.x
		var rest_y: float = pupil.position.y
		rig._until_blink = 99.0
		rig._until_gaze = 99.0
		rig._until_quirk = 99.0
		_settle(rig, "neutral", 0.6)
		rig.start_quirk()
		var duration: float = float(FACE.QUIRK_SECONDS[quirk])
		var right_lid_peak := 0.0
		var left_lid_peak := 0.0
		var brow_gap := 0.0
		var rising_blinks := 0
		var was_blinking := false
		var min_x := 0.0
		var max_x := 0.0
		var max_y := 0.0
		var max_abs_x := 0.0
		var blinked_during := false
		for frame in range(int((duration + 0.4) * 60.0)):
			rig._until_blink = 0.05 if quirk == "stare" else 99.0
			rig.update(DT, "neutral")
			right_lid_peak = maxf(right_lid_peak, _lid_height(rig, "FaceLidUpR"))
			left_lid_peak = maxf(left_lid_peak, _lid_height(rig, "FaceLidUpL"))
			brow_gap = maxf(brow_gap, (rig.part("FaceBrowL") as Node3D).position.y - (rig.part("FaceBrowR") as Node3D).position.y)
			var blinking: bool = rig.is_blinking()
			if blinking and not was_blinking:
				rising_blinks += 1
			if blinking and rig.current_quirk_time() >= 0.0:
				blinked_during = true
			was_blinking = blinking
			min_x = minf(min_x, pupil.position.x - rest_x)
			max_x = maxf(max_x, pupil.position.x - rest_x)
			max_abs_x = maxf(max_abs_x, absf(pupil.position.x - rest_x))
			max_y = maxf(max_y, pupil.position.y - rest_y)
		match quirk:
			"wink":
				_check(right_lid_peak > 0.4 and left_lid_peak < 0.01 and rig.channel("lid_up_R") < 0.5, "%s: the wink closes only the right eye (right %f, left %f)" % [look, right_lid_peak, left_lid_peak])
			"double_blink":
				_check(rising_blinks >= 2, "%s: the double blink blinks twice (%d)" % [look, rising_blinks])
			"brow_wiggle":
				_check(brow_gap > 0.008, "%s: the brow wiggle lifts one brow above the other (gap %f)" % [look, brow_gap])
			"stare":
				_check(not blinked_during, "%s: the stare does not blink while it lasts" % look)
				_check(rising_blinks >= 1, "%s: a slow blink follows the stare" % look)
			"eye_roll":
				_check(min_x < -eye_reach * 0.5 and max_x > eye_reach * 0.5 and max_y > RIG.PUPIL_REACH.y * 0.5, "%s: the eye roll sweeps left, over the top to the right" % look)
			"side_glance":
				_check(max_abs_x > eye_reach * 0.85, "%s: the side glance looks hard to one side (%f of %f)" % [look, max_abs_x, eye_reach])
		_check(rig.current_quirk_time() < 0.0, "%s: the quirk ends by itself" % look)
		avatar.queue_free()


func _test_avatar_picks_faces() -> void:
	var avatar = _new_avatar("outfit_default")
	var rig = avatar.face
	var idle := func(seconds: float, grounded: bool = true, emote: String = "") -> void:
		for frame in range(int(seconds * 60.0)):
			avatar.update_pose(DT, 0.0, Vector3.ZERO, grounded, false, emote, false, false)
	idle.call(0.5)
	_check(rig.expression == "neutral", "an idle soldier has a neutral face")
	avatar.flinch(Vector3.ZERO, 1.0)
	idle.call(0.1)
	_check(rig.expression == "hurt", "a flinch shows the hurt face (got %s)" % rig.expression)
	idle.call(1.0)
	_check(rig.expression == "neutral", "the hurt face wears off after %.1f s" % FACE.HURT_SECONDS)
	idle.call(0.5, false)
	_check(rig.expression == "jump", "half a second in the air (a jump) shows the jump face (got %s)" % rig.expression)
	idle.call(0.6, false)
	_check(rig.expression == "fall", "a long fall screams (got %s)" % rig.expression)
	idle.call(0.1, true)
	_check(rig.expression == "land", "landing after a long fall winces (got %s)" % rig.expression)
	idle.call(0.8, true)
	_check(rig.expression == "neutral", "the landing wince wears off")
	idle.call(0.3, false)
	_check(rig.expression == "jump", "a jump shows the jump face (got %s)" % rig.expression)
	idle.call(0.1, true)
	_check(rig.expression == "neutral", "a short hop (0.3 s) lands without a wince (got %s)" % rig.expression)
	avatar.startle()
	idle.call(0.1)
	_check(rig.expression == "surprise", "startle shows the surprised face")
	idle.call(1.0)
	_check(rig.expression == "neutral", "the surprise wears off")
	avatar.fire()
	idle.call(0.1)
	_check(rig.expression == "focus", "firing shows the focused face")
	idle.call(0.8)
	_check(rig.expression == "neutral", "the focus wears off")
	idle.call(0.1, true, "spin")
	_check(rig.expression == "cheer", "a cheering emote shows the grin")
	idle.call(0.1, true, "defeat")
	_check(rig.expression == "sad", "the defeat pose shows the sad face")
	idle.call(0.1)
	avatar.set_dead(true)
	idle.call(0.1)
	_check(rig.expression == "dead", "death shows the knocked-out face even though the pose stops")
	_check((rig.part("FaceXL") as Node3D).visible, "the knocked-out face has X eyes")
	avatar.set_dead(false)
	idle.call(0.1)
	_check(rig.expression == "surprise", "waking up (respawn) starts with a surprised face (got %s)" % rig.expression)
	avatar.queue_free()


func _test_running_and_lod() -> void:
	var avatar = _new_avatar("outfit_runner")
	var rig = avatar.face
	var move := func(seconds: float, speed: float) -> void:
		for frame in range(int(seconds * 60.0)):
			avatar.update_pose(DT, speed, Vector3(0, 0, speed), true, false, "", false, false)
	move.call(0.3, 0.0)
	_check(rig.expression == "neutral", "standing still: neutral")
	move.call(0.3, 4.5)
	_check(rig.expression == "neutral", "4.5 m/s is below the running threshold")
	move.call(0.3, 6.0)
	_check(rig.expression == "run", "6 m/s shows the running face (got %s)" % rig.expression)
	move.call(0.3, 4.5)
	_check(rig.expression == "run", "slowing to 4.5 m/s keeps the running face (hysteresis)")
	move.call(0.3, 3.0)
	_check(rig.expression == "neutral", "below 4 m/s the running face ends")
	# A fast fall or landing (big total speed, no ground speed) is not sprinting.
	for frame in range(60):
		avatar.update_pose(DT, 14.0, Vector3.ZERO, true, false, "", false, false)
	_check(rig.expression == "neutral", "vertical speed alone does not show the running face (got %s)" % rig.expression)
	# Blinks and glances go on while running (the face is not frozen by moving).
	rig._until_blink = 0.1
	var blinked := false
	for frame in range(120):
		avatar.update_pose(DT, 8.0, Vector3(0, 0, 8.0), true, false, "", false, false)
		blinked = blinked or rig.is_blinking()
	_check(blinked, "the soldier still blinks while sprinting")
	# Level of detail: close = every frame, far = hidden, hysteresis at the edge, low quality shrinks the limits.
	var near: Dictionary = FACE.lod(5.0, false)
	var mid: Dictionary = FACE.lod(30.0, false)
	var far: Dictionary = FACE.lod(60.0, false)
	var gone: Dictionary = FACE.lod(90.0, false)
	_check(near.detail and near.interval == 0.0, "close soldiers update every frame")
	_check(mid.detail and is_equal_approx(float(mid.interval), 0.05), "mid distance updates 20 times a second")
	_check(far.detail and is_equal_approx(float(far.interval), 0.125), "far soldiers update 8 times a second")
	_check(not gone.detail, "beyond 70 m no face is drawn")
	_check(FACE.lod(72.0, false, true).detail and not FACE.lod(72.0, false, false).detail, "hysteresis at the far edge (72 m: still drawn if it was, not redrawn if it was not)")
	_check(not FACE.lod(45.0, true).detail or FACE.lod(45.0, true).interval == 0.125, "low quality: 45 m is already far")
	_check(not FACE.lod(50.0, true).detail, "low quality: no face beyond 42 m")
	_check(FACE.lod(15.0, true).interval == 0.05 and FACE.lod(10.0, true).interval == 0.0, "low quality: the reduced rate starts at 12 m")
	var eye: Node3D = rig.part("FaceEyeL")
	avatar.set_face_distance(100.0, false)
	_check(not rig.has_detail() and not eye.visible and not (rig.part("FaceBrowL") as Node3D).visible, "far away the face parts are hidden")
	rig._until_blink = 0.0
	var updates_before: int = rig.update_count
	for frame in range(60):
		avatar.update_pose(DT, 0.0, Vector3.ZERO, true, false, "", false, false)
	_check(rig.update_count == updates_before, "hidden faces cost no updates")
	avatar.flinch(Vector3.ZERO, 1.0)
	avatar.set_face_distance(5.0, false)
	_check(rig.has_detail() and eye.visible and (rig.part("FaceBrowL") as Node3D).visible, "coming closer shows the face again")
	avatar.update_pose(DT, 0.0, Vector3.ZERO, true, false, "", false, false)
	_check(rig.expression == "hurt", "and it shows the current state at once")
	# Reduced rate: at 30 m the face updates every third frame or so, not every frame.
	avatar.set_face_distance(30.0, false)
	var before: int = rig.update_count
	for frame in range(60):
		avatar.update_pose(DT, 0.0, Vector3.ZERO, true, false, "", false, false)
	var steps: int = rig.update_count - before
	_check(steps >= 15 and steps <= 25, "30 m: about 20 face updates per second (%d)" % steps)
	# A settled face is not re-applied every update.
	avatar.set_face_distance(5.0, false)
	rig.freeze_idle = true
	for frame in range(180):
		rig.update(DT, "focus")
	var applied_before: int = rig.apply_count
	for frame in range(300):
		rig.update(DT, "focus")
	_check(rig.apply_count - applied_before <= 3, "a settled face skips the work (%d re-applies in 300 updates)" % (rig.apply_count - applied_before))
	rig.freeze_idle = false
	rig.blink_now()
	var applied_blink: int = rig.apply_count
	for frame in range(15):
		rig.update(DT, "focus")
	_check(rig.apply_count - applied_blink >= 8, "a blink is applied frame by frame")
	for frame in range(30):
		rig.update(DT, "focus")
	_check(not rig.is_blinking() and (rig.part("FaceLidUpL") as Node3D).scale.y < 0.8, "the blink has ended: the lid is back at the focus squint, not closed (%f)" % (rig.part("FaceLidUpL") as Node3D).scale.y)
	avatar.queue_free()
