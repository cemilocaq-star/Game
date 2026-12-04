extends SceneTree
## Renders the arena in every time of day (scripts/time_of_day.gd) from the plaza and from above.
## Needs a display (xvfb + software GL). Set OXENWAR_CAPTURE_DIR.

class OfflineGame extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Map capture"
		player_profile = {"avatar_color_id": "color_cyan", "outfit_id": "outfit_default"}
		selected_map_index = 4
		pending_launch_action = "practice"

	func _start_multiplayer_client() -> void:
		network = NETWORK_SCRIPT.new()
		network.name = "OxenWarNet"
		add_child(network)

	func _send_presence_heartbeat() -> void:
		pass

var output := ""
var game: Node3D

func _initialize() -> void:
	call_deferred("_run")

func _save(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.save_png(output.path_join(name + ".png")) != OK:
		push_error("Capture failed: " + name)
		quit(1)
	print("CAPTURE " + name)

func _run() -> void:
	output = OS.get_environment("OXENWAR_CAPTURE_DIR")
	if output.is_empty():
		push_error("Set OXENWAR_CAPTURE_DIR")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 720)
	game = OfflineGame.new()
	root.add_child(game)
	await create_timer(1.0).timeout
	var player: Node3D = game.get("player")
	player.set("_intro_left", 0.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var review := Camera3D.new()
	game.add_child(review)
	review.far = 400.0
	review.current = true
	var graphics = game.get("graphics")
	for id in ["day", "sunset", "overcast", "night"]:
		graphics.set_time_of_day(id)
		await create_timer(0.3).timeout
		review.position = Vector3(0.0, 1.7, 18.0)
		review.look_at(Vector3(0.0, 0.5, -8.0))
		await _save("tod_%s_plaza" % id)
		review.position = Vector3(0.0, 85.0, 80.0)
		review.look_at(Vector3.ZERO)
		await _save("tod_%s_overview" % id)
	game.free()
	quit(0)
