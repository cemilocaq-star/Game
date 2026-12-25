extends SceneTree
## Fixed camera views of the real Citadel (walls, floors, plaza, canal, base) for before/after comparison of the map's
## look. Uses only main.gd's normal map build, so the SAME script runs on an older checkout.
##   OXENWAR_CAPTURE_DIR=<dir> [OXENWAR_FORCE_TOUCH=1] xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_map_views.gd
## Prints one `MAPVIEW` line per picture with draw calls and primitives (software GL: relative numbers, not device timing).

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


## name, eye, look-at target
const VIEWS := [
	["plaza_floor", Vector3(0.0, 1.7, -12.0), Vector3(0.0, 0.2, 8.0)],
	["avenue_west", Vector3(-6.0, 1.7, 1.0), Vector3(-42.0, 2.2, 0.0)],
	["avenue_east", Vector3(6.0, 1.7, -1.0), Vector3(42.0, 2.2, 0.0)],
	["south_alley", Vector3(-8.0, 1.7, 22.0), Vector3(-30.0, 2.5, 38.0)],
	["canal_bank", Vector3(-10.0, 1.7, -30.0), Vector3(-2.0, 0.5, -42.0)],
	["blue_gate", Vector3(-48.0, 1.7, 3.0), Vector3(-62.0, 3.5, 0.0)],
	["wall_closeup", Vector3(-30.0, 1.7, 9.0), Vector3(-30.0, 2.0, 18.0)],
	["wall_oblique", Vector3(-34.0, 1.7, 10.0), Vector3(-26.0, 2.5, 20.0)],
	["hall_facade", Vector3(-3.0, 1.7, -14.0), Vector3(-8.0, 2.6, -23.0)],
	["inn_facade", Vector3(3.0, 1.7, 28.0), Vector3(0.0, 2.6, 37.0)],
	["gate_towers", Vector3(-46.0, 1.7, -6.0), Vector3(-56.0, 3.0, -14.0)],
	["keep_corner", Vector3(-62.0, 1.7, -2.0), Vector3(-73.5, 3.0, -9.0)],
	["outer_wall", Vector3(-66.0, 1.7, 4.0), Vector3(-79.0, 6.0, 0.0)],
	["brick_closeup", Vector3(-7.4, 1.6, 18.0), Vector3(-9.0, 1.8, 22.0)],
	["brick_oblique", Vector3(-6.0, 1.7, 15.5), Vector3(-9.0, 2.0, 25.0)],
	["fountain_spray", Vector3(4.5, 1.8, 4.5), Vector3(0.0, 1.6, 0.0), 1.2],
	["weir_spray", Vector3(4.2, -0.5, -39.2), Vector3(0.6, -1.7, -39.5), 1.2],
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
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
	camera.fov = 75.0
	camera.current = true
	var views: Array = VIEWS
	var views_file := OS.get_environment("OXENWAR_VIEWS_FILE")
	if not views_file.is_empty():
		# [[name, [ex, ey, ez], [lx, ly, lz]], ...] survey tours without editing this script
		views = []
		for entry: Array in JSON.parse_string(FileAccess.get_file_as_string(views_file)):
			views.append([entry[0], Vector3(entry[1][0], entry[1][1], entry[1][2]), Vector3(entry[2][0], entry[2][1], entry[2][2])])
	var only := OS.get_environment("OXENWAR_CAPTURE_ONLY")
	for view: Array in views:
		if not only.is_empty() and not only.split(",").has(view[0]):
			continue
		camera.position = view[1]
		camera.look_at(view[2])
		for _i in range(6):
			await process_frame
		# streamed pieces (relief) refill on a 4 Hz tick after the camera jumps
		await create_timer(0.7).timeout
		# an optional fourth entry waits that many seconds (spray needs a moment to fill the air)
		if view.size() > 3:
			await create_timer(float(view[3])).timeout
		await RenderingServer.frame_post_draw
		var file := "%s_%s.png" % [profile, view[0]]
		root.get_texture().get_image().save_png(out.path_join(file))
		var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var textures := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
		print("MAPVIEW %s draws=%d primitives=%d texture_mem=%d" % [file, draws, prims, textures])
	game.free()
	quit()
