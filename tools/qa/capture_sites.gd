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
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 720)
	game = OfflineGame.new()
	root.add_child(game)
	await create_timer(1.0).timeout
	var player: Node3D = game.get("player")
	player.set("_intro_left", 0.0)
	player.visible = false
	var review := Camera3D.new()
	game.add_child(review)
	review.far = 400.0
	review.current = true
	var quality := OS.get_environment("OXENWAR_CAPTURE_QUALITY")
	if quality != "":
		var graphics = game.get("graphics")
		graphics.quality_setting = quality.to_upper()
		graphics._resolve_quality()
		graphics._apply_quality()
	game.get("graphics").set_time_of_day("day")
	await create_timer(0.3).timeout
	var shots := {
		"siteA": [Vector3(-16.0, 9.0, -43.0), Vector3(0.0, 0.0, -30.0)],
		"siteB": [Vector3(0.0, 4.0, 14.5), Vector3(0.0, 0.0, 30.0)],
		"siteB_approach": [Vector3(-13.0, 1.7, 12.0), Vector3(0.0, 1.0, 28.0)],
		"top": [Vector3(0.0, 95.0, 1.0), Vector3(0.0, 0.0, 0.0)],
	}
	for key in shots:
		review.position = shots[key][0]
		review.look_at(shots[key][1])
		await _save("cap_" + key)
	game.free()
	quit(0)
