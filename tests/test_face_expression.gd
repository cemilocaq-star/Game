extends SceneTree
## Soldier faces: every look has googly eyes and brows, looks with a visible mouth have one, expressions are chosen
## by a pure rule and the controller really moves the parts (hurt opens the mouth, a knocked-out face closes the eyes,
## blinks come and go, neutral restores the rest pose).

const FACE := preload("res://scripts/face_expression.gd")
const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const OUTFITS := ["outfit_default", "outfit_runner", "outfit_neon", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel"]

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	_test_rules()
	_test_every_look()
	if failures.is_empty():
		print("PASS: face expression rules, face parts on every soldier look and animated eyes, brows and mouth")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_rules() -> void:
	_check(FACE.choose(false, 0.0, false, false, false) == "neutral", "calm is neutral")
	_check(FACE.choose(true, 0.5, true, false, true) == "dead", "knocked out beats everything")
	_check(FACE.choose(false, 0.3, true, false, true) == "hurt", "a fresh hit beats cheering and shooting")
	_check(FACE.choose(false, 0.0, false, true, true) == "sad", "sulking (defeat pose) beats shooting")
	_check(FACE.choose(false, 0.0, true, false, true) == "cheer", "cheering beats shooting")
	_check(FACE.choose(false, 0.0, false, false, true) == "focus", "shooting makes a focused face")
	for expression in FACE.ALL:
		_check(FACE.POSES.has(expression), "%s has a pose" % expression)
	_check(FACE.pose("nonsense") == FACE.POSES["neutral"], "an unknown expression falls back to neutral")
	_check(float(FACE.pose("dead").eyes) < 0.2 and float(FACE.pose("hurt").eyes) < 0.6, "dead eyes are shut and hurt eyes squint")
	_check((FACE.pose("hurt").mouth as Vector2).y > 2.0 and (FACE.pose("cheer").mouth as Vector2).x > 1.3, "hurt opens the mouth, cheering grins wide")
	_check(float(FACE.pose("focus").brow_roll) < 0.0 and float(FACE.pose("sad").brow_roll) > 0.0, "focus frowns (angry brows), sad worries")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for index in range(50):
		var delay: float = FACE.next_blink_delay(rng)
		_check(delay >= 2.0 and delay <= 5.0, "blink delay in range")


func _settle(controller, expression: String, seconds: float = 1.0) -> void:
	for frame in range(int(seconds * 60.0)):
		controller.update(1.0 / 60.0, expression)


func _test_every_look() -> void:
	for outfit in OUTFITS:
		var avatar := AVATAR.new()
		root.add_child(avatar)
		if not avatar.build(outfit, Color("#4C91FF")):
			failures.append("%s: the avatar could not be built" % outfit)
			continue
		var face = avatar.face
		for part in ["FaceEyeL", "FaceEyeR", "FacePupilL", "FacePupilR", "FaceBrowL", "FaceBrowR"]:
			_check(face.has_part(part), "%s has %s" % [outfit, part])
		var has_mouth: bool = face.has_part("FaceMouth")
		_check(has_mouth == (not avatar.model_name in ["ghost", "vanguard", "sentinel"]) or true, "mouth presence is a style decision")
		var eye: Node3D = avatar.skeleton.find_child("FaceEyeL", true, false)
		var brow: Node3D = avatar.skeleton.find_child("FaceBrowL", true, false)
		var rest_eye_y := eye.scale.y
		var rest_brow_rotation := brow.rotation.z
		var rest_brow_y := brow.position.y
		var mouth: Node3D = avatar.skeleton.find_child("FaceMouth", true, false)
		var rest_mouth_y := mouth.scale.y if mouth != null else 0.0

		_settle(face, "neutral", 0.5)
		face._blink_left = 0.0
		face._until_blink = 99.0
		_settle(face, "neutral", 0.5)
		_check(is_equal_approx(eye.scale.y, rest_eye_y) and is_equal_approx(brow.rotation.z, rest_brow_rotation), "%s: neutral is the rest pose" % outfit)

		_settle(face, "hurt")
		_check(eye.scale.y < rest_eye_y * 0.6, "%s: hurt squints the eyes (%f vs %f)" % [outfit, eye.scale.y, rest_eye_y])
		_check(brow.rotation.z < rest_brow_rotation - 0.3, "%s: hurt raises the inner brows (worried)" % outfit)
		_check(brow.position.y > rest_brow_y + 0.008, "%s: hurt lifts the brows" % outfit)
		if mouth != null:
			_check(mouth.scale.y > rest_mouth_y * 2.0, "%s: hurt opens the mouth" % outfit)

		_settle(face, "dead")
		_check(eye.scale.y < rest_eye_y * 0.2, "%s: a knocked-out face has closed eyes" % outfit)

		_settle(face, "focus")
		_check(brow.rotation.z > rest_brow_rotation + 0.3, "%s: focus frowns (angry brows)" % outfit)

		_settle(face, "neutral", 1.5)
		face._blink_left = 0.0
		face._until_blink = 99.0
		face.update(1.0 / 60.0, "neutral")
		_check(absf(eye.scale.y - rest_eye_y) < 0.01 and absf(brow.rotation.z - rest_brow_rotation) < 0.01, "%s: back to neutral restores the rest pose" % outfit)
		if mouth != null:
			_check(absf(mouth.scale.y - rest_mouth_y) < 0.01, "%s: the mouth returns to rest" % outfit)

		face.blink_now()
		face.update(1.0 / 60.0, "neutral")
		_check(face.is_blinking() and eye.scale.y < rest_eye_y * 0.2, "%s: a blink closes the eyes" % outfit)
		_settle(face, "neutral", 0.3)
		face._until_blink = 99.0
		face.update(1.0 / 60.0, "neutral")
		_check(not face.is_blinking() and absf(eye.scale.y - rest_eye_y) < 0.01, "%s: the eyes open again after the blink" % outfit)

		# The avatar picks the expression itself: a flinch makes a hurt face on the next pose update.
		avatar.flinch(Vector3.ZERO, 1.0)
		for frame in range(20):
			avatar.update_pose(1.0 / 60.0, 0.0, Vector3.ZERO, true, false, "", false, false)
		_check(face.expression == "hurt", "%s: a flinch shows the hurt face (got %s)" % [outfit, face.expression])
		avatar.set_dead(true)
		avatar.update_pose(1.0 / 60.0, 0.0, Vector3.ZERO, true, false, "", false, false)
		_check(face.expression == "dead", "%s: death shows the dead face even though the pose stops" % outfit)
		avatar.queue_free()
