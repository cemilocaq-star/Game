extends SceneTree
## Renders every map from an overview camera and from player height at several spots, so the surface
## detail and any gaps are visible. Needs a display (xvfb + software GL). Set OXENWAR_CAPTURE_DIR.
## Optional: OXENWAR_CAPTURE_MAPS="4,5" limits the maps.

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

const ARENA_COUNT := 1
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
	var maps: Array = range(ARENA_COUNT)
	var wanted := OS.get_environment("OXENWAR_CAPTURE_MAPS")
	if not wanted.is_empty():
		maps = []
		for part in wanted.split(","):
			maps.append(int(part))
	var review := Camera3D.new()
	game.add_child(review)
	review.far = 400.0
	for map in maps:
		game.set("active_map_index", map)
		game.call("_rebuild_arena")
		await create_timer(0.3).timeout
		review.current = true
		review.position = Vector3(0.0, 85.0, 80.0)
		review.look_at(Vector3.ZERO)
		await _save("map_%d_overview" % map)
		# Eye-level views from the two spawn sides and the middle.
		var views := [
			[Vector3(-40.0, 1.7, 6.0), Vector3(0.0, 1.0, 0.0)],
			[Vector3(0.0, 1.7, 18.0), Vector3(0.0, 0.5, -8.0)],
			[Vector3(10.0, 1.7, 36.0), Vector3(30.0, 1.0, 30.0)],
			[Vector3(0.0, 1.7, 0.0), Vector3(0.0, 0.0, 12.0)]
		]
		# Extra eye-level views: OXENWAR_CAPTURE_VIEWS="x,z,look_x,look_z;..." (camera 1.7 m high), saved as
		# map_<n>_view_<i>.png. Used to look at the spots that tools/qa/measure_map_emptiness.gd reports.
		var custom := OS.get_environment("OXENWAR_CAPTURE_VIEWS")
		if not custom.is_empty():
			views = []
			for entry in custom.split(";"):
				var v := entry.split(",")
				if v.size() == 4:
					views.append([Vector3(float(v[0]), 1.7, float(v[1])), Vector3(float(v[2]), 1.0, float(v[3]))])
			for i in range(views.size()):
				review.position = views[i][0]
				review.look_at(views[i][1])
				await _save("map_%d_view_%d" % [map, i])
			continue
		for i in range(views.size()):
			review.position = views[i][0]
			review.look_at(views[i][1])
			await _save("map_%d_eye_%d" % [map, i])
	game.free()
	quit()
