extends SceneTree
## An emote is a pose for standing still. The shared rule (EmoteCatalog.is_interrupted) and the real server body:
## the emote survives standing still (even with the sprint key held) and ends on movement, a jump, a slide, a
## dash, leaving the ground and a hit, so nobody sees a player dancing while running or shooting.

const EMOTES := preload("res://scripts/emote_catalog.gd")
const SERVER_PLAYER_SCRIPT := preload("res://scripts/oxenwar_server_player.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	# The pure rule.
	_check(not EMOTES.is_interrupted(Vector2.ZERO, true, false, false), "standing still keeps the emote")
	_check(not EMOTES.is_interrupted(Vector2(0.1, 0.0), true, false, false), "stick noise below 0.2 keeps the emote")
	_check(EMOTES.is_interrupted(Vector2(0.0, -1.0), true, false, false), "walking ends the emote")
	_check(EMOTES.is_interrupted(Vector2(0.3, 0.0), true, false, false), "strafing ends the emote")
	_check(EMOTES.is_interrupted(Vector2.ZERO, false, false, false), "leaving the ground ends the emote")
	_check(EMOTES.is_interrupted(Vector2.ZERO, true, true, false), "a slide ends the emote")
	_check(EMOTES.is_interrupted(Vector2.ZERO, true, false, true), "an action (jump, dash, shot) ends the emote")

	# The real server body on a floor.
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(floor_body)
	var body := CharacterBody3D.new()
	body.set_script(SERVER_PLAYER_SCRIPT)
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	collider.shape = capsule
	collider.position.y = 0.9
	body.add_child(collider)
	body.collision_layer = 2
	body.collision_mask = 1
	body.position = Vector3(0.0, 0.2, 0.0)
	root.add_child(body)
	for i in range(40):
		await physics_frame

	body.emote_id = "wave"
	body.sprinting = true # the key alone, without moving, is no action
	for i in range(30):
		await physics_frame
	_check(body.emote_id == "wave", "the emote survives 0.5 s of standing still (sprint key held)")

	body.input_vector = Vector2(0.0, -1.0)
	await physics_frame
	await physics_frame
	_check(body.emote_id == "", "moving forward ends the emote on the server")
	body.input_vector = Vector2.ZERO
	for i in range(20):
		await physics_frame

	body.emote_id = "robot"
	body.jump_requested = true
	await physics_frame
	await physics_frame
	_check(body.emote_id == "", "a jump ends the emote")
	for i in range(80):
		await physics_frame

	body.emote_id = "clap"
	await physics_frame
	_check(body.emote_id == "clap", "back on the ground and standing still the emote can start again")
	body.dash_requested = true
	await physics_frame
	await physics_frame
	_check(body.emote_id == "", "a dash ends the emote")
	for i in range(80):
		await physics_frame

	body.emote_id = "flex"
	body.spawn_protect_left = 0.0
	body.apply_damage(10.0)
	_check(body.emote_id == "", "taking damage ends the emote")

	body.queue_free()
	floor_body.queue_free()
	await physics_frame
	if failures.is_empty():
		print("PASS: emotes end on movement, jump, slide, dash, leaving the ground and hits")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
