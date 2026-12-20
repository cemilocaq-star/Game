extends SceneTree
## Water and waterfalls in the real Citadel: stills of the fountain cascade, the canal and the weir, and a frame sequence
## (default 8 s at 12 fps) with the shader clock stepped by hand, so the motion is deterministic and evenly timed even though software GL
## renders slowly. Phone profile: OXENWAR_FORCE_TOUCH=1. Output: OXENWAR_CAPTURE_DIR (stills + sequence/f%03d.png), WATER lines on stdout.
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_water.gd
## Works on an older checkout too (before pictures): time freezing is skipped when water_visuals.gd does not exist.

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


const STILLS := [
	["fountain_cascade", Vector3(0.0, 2.1, -8.5), Vector3(0.0, 1.9, 0.0)],
	["fountain_close", Vector3(1.0, 1.7, -5.2), Vector3(0.0, 1.8, 0.0)],
	["fountain_top", Vector3(0.0, 5.2, -6.5), Vector3(0.0, 1.0, 0.0)],
	["canal_top", Vector3(-6.0, 4.0, -33.0), Vector3(2.0, -1.6, -39.5)],
	["canal_flow", Vector3(-14.0, 1.7, -34.0), Vector3(4.0, -1.6, -39.5)],
	["canal_downstream", Vector3(14.0, 1.7, -34.5), Vector3(-6.0, -1.6, -39.5)],
	["weir", Vector3(13.0, 2.4, -33.0), Vector3(0.7, -2.0, -39.8)],
	["well", Vector3(-44.0, 1.7, 9.0), Vector3(-47.0, 0.9, 13.0)],
]
const SEQUENCE_VIEW := ["fountain_cascade", Vector3(0.0, 2.1, -8.5), Vector3(0.0, 1.9, 0.0)]
const FPS := 12.0


func _initialize() -> void:
	call_deferred("_run")


func _freeze(game: Node, seconds: float) -> void:
	if ResourceLoader.exists("res://scripts/maps/water_visuals.gd"):
		load("res://scripts/maps/water_visuals.gd").freeze_time(game, seconds)


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out.path_join("sequence"))
	var profile := "phone" if OS.get_environment("OXENWAR_FORCE_TOUCH") == "1" else "desktop"
	var seconds := float(OS.get_environment("OXENWAR_SEQUENCE_SECONDS")) if not OS.get_environment("OXENWAR_SEQUENCE_SECONDS").is_empty() else 8.0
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
	for view: Array in STILLS:
		camera.position = view[1]
		camera.look_at(view[2])
		_freeze(game, 3.7)
		for _i in range(5):
			await process_frame
		await RenderingServer.frame_post_draw
		var file := "%s_%s.png" % [profile, view[0]]
		root.get_texture().get_image().save_png(out.path_join(file))
		var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("WATER %s draws=%d primitives=%d" % [file, draws, prims])
	camera.position = SEQUENCE_VIEW[1]
	camera.look_at(SEQUENCE_VIEW[2])
	var frames := int(seconds * FPS)
	for i in range(frames):
		_freeze(game, float(i) / FPS)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("sequence").path_join("f%03d.png" % i))
	print("WATER sequence %d frames = %.1f s at %d fps" % [frames, seconds, int(FPS)])
	game.free()
	quit()
