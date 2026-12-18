extends SceneTree
## Close-up pictures of arbitrary spots of the real Citadel. The list comes from a JSON file:
##   [{"name": "bell", "eye": [x, y, z], "target": [x, y, z], "fov": 60}, ...]
##   OXENWAR_SPOTS=<file.json> OXENWAR_CAPTURE_DIR=<dir> [OXENWAR_FORCE_TOUCH=1] xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_spots.gd
## Only main.gd's normal map build is used, so the same script runs on an older checkout (before/after).

class Game extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Capture"
		player_profile = {"avatar_color_id": "color_cyan", "outfit_id": "outfit_default"}
		pending_launch_action = "practice"

	func _start_multiplayer_client() -> void:
		network = NETWORK_SCRIPT.new()
		network.name = "OxenWarNet"
		add_child(network)

	func _send_presence_heartbeat() -> void:
		pass


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	var spots: Variant = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("OXENWAR_SPOTS")))
	if not (spots is Array):
		push_error("OXENWAR_SPOTS must point at a JSON list")
		quit(1)
		return
	var profile := "phone" if OS.get_environment("OXENWAR_FORCE_TOUCH") == "1" else "desktop"
	root.size = Vector2i(1280, 720)
	var game := Game.new()
	root.add_child(game)
	await process_frame
	await create_timer(1.0).timeout
	var player: Node3D = game.get("player")
	player.set("_intro_left", 0.0)
	player.global_position = Vector3(300.0, 0.0, 300.0)
	await create_timer(0.3).timeout
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.far = 400.0
	camera.current = true
	for spot: Dictionary in spots:
		var eye: Array = spot.eye
		var target: Array = spot.target
		camera.fov = float(spot.get("fov", 70.0))
		camera.position = Vector3(eye[0], eye[1], eye[2])
		camera.look_at(Vector3(target[0], target[1], target[2]))
		for _i in range(6):
			await process_frame
		await RenderingServer.frame_post_draw
		var file := "%s_%s.png" % [profile, spot.name]
		root.get_texture().get_image().save_png(out.path_join(file))
		print("SPOT %s" % file)
	game.free()
	quit()
