extends SceneTree
## Render cost of a full match scene from fixed eye positions, per quality tier: the built Citadel with its town and
## TEN other players spread over the map (near, far, behind walls). Prints draw calls, primitives, objects, video and
## static memory, the arena build time and the CPU time the other players' update costs per frame.
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/measure_match_render.gd
##   add OXENWAR_FORCE_TOUCH=1 for the phone profile.
## The renderer here is software GL: the counters are meaningful, frame rate is not and is not reported.

class Game extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Measure"
		player_profile = {"avatar_color_id": "color_cyan", "outfit_id": "outfit_default"}
		pending_launch_action = "practice"

	func _start_multiplayer_client() -> void:
		network = NETWORK_SCRIPT.new()
		network.name = "OxenWarNet"
		add_child(network)

	func _send_presence_heartbeat() -> void:
		pass


const OUTFITS := ["outfit_default", "outfit_scout", "outfit_neon_ranger", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel"]
## Where the ten other players stand: in view of the plaza camera, across the map and behind buildings.
const PLAYERS := [
	Vector3(3, 0, 6), Vector3(-6, 0, 0), Vector3(10, 0, -12), Vector3(-30, 0, 6), Vector3(40, 0, 2),
	Vector3(70, 0, 0), Vector3(-70, 0, 3), Vector3(20, 0, 34), Vector3(-24, 0, 40), Vector3(0, 0, -30),
]
const VIEWS := {
	"plaza": [Vector3(0.0, 1.7, 18.0), Vector3(0.0, 0.5, -8.0)],
	"blue_spawn": [Vector3(-66.0, 1.7, 0.0), Vector3(0.0, 1.0, 0.0)],
	"avenue_west": [Vector3(-40.0, 1.7, 6.0), Vector3(0.0, 1.0, 0.0)],
	"south_alley": [Vector3(10.0, 1.7, 36.0), Vector3(30.0, 1.0, 30.0)],
	"facing_wall": [Vector3(-14.0, 1.7, 14.0), Vector3(-14.0, 1.7, 40.0)],
	"overview": [Vector3(0.0, 85.0, 80.0), Vector3.ZERO],
}

var game: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _info() -> Array:
	for _i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	return [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
	]


func _run() -> void:
	var output := OS.get_environment("OXENWAR_CAPTURE_DIR")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
	var profile := "phone" if OS.get_environment("OXENWAR_FORCE_TOUCH") == "1" else "desktop"
	root.size = Vector2i(1280, 720)
	# OXENWAR_MEASURE_TIER=LOW|MEDIUM|HIGH starts the match IN that tier (map-time choices such as wall trim follow it) and only that
	# tier's rows are meaningful; the quality setting file is restored afterwards.
	var forced_tier := OS.get_environment("OXENWAR_MEASURE_TIER")
	var settings_backup := ""
	var settings_path: String = preload("res://scripts/graphics_manager.gd").SETTINGS_PATH
	if not forced_tier.is_empty():
		settings_backup = FileAccess.get_file_as_string(settings_path) if FileAccess.file_exists(settings_path) else ""
		var forced := ConfigFile.new()
		forced.load(settings_path)
		forced.set_value("graphics", "quality", forced_tier)
		forced.save(settings_path)
	var started := Time.get_ticks_usec()
	game = Game.new()
	root.add_child(game)
	await process_frame
	print("RENDER %s scene_start_ms=%.0f" % [profile, float(Time.get_ticks_usec() - started) / 1000.0])
	await create_timer(0.8).timeout
	var player: Node3D = game.get("player")
	player.set("_intro_left", 0.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var spawn_started := Time.get_ticks_usec()
	for index in range(PLAYERS.size()):
		var at: Vector3 = PLAYERS[index]
		game.call("_on_remote_player_state", 100 + index, {
			"display_name": "P%d" % index, "outfit_id": OUTFITS[index % OUTFITS.size()], "color": "#27D7E7",
			"team_id": "red" if index % 2 == 0 else "blue", "position": at, "yaw": 0.0, "grounded": true,
			"equipped_weapon_id": "assault_rifle", "health": 100.0,
		})
	print("RENDER %s ten_players_build_ms=%.0f" % [profile, float(Time.get_ticks_usec() - spawn_started) / 1000.0])
	await create_timer(0.6).timeout
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.far = 400.0
	camera.current = true
	for tier in (["LOW", "MEDIUM", "HIGH"] if forced_tier.is_empty() else [forced_tier]):
		game.get("graphics").set_quality(tier)
		await create_timer(0.3).timeout
		for view: String in VIEWS:
			camera.position = VIEWS[view][0]
			camera.look_at(VIEWS[view][1])
			var info: Array = await _info()
			print("RENDER %s %s %s draws=%d primitives=%d objects=%d" % [profile, tier, view, info[0], info[1], info[2]])
			if tier == "MEDIUM" and not output.is_empty():
				root.get_texture().get_image().save_png(output.path_join("%s_%s.png" % [profile, view]))
			# The same picture with occlusion culling switched off, to see what it saves (and that nothing changes).
			if tier == "MEDIUM" and root.use_occlusion_culling:
				root.use_occlusion_culling = false
				var open: Array = await _info()
				print("RENDER %s %s %s occlusion_off draws=%d primitives=%d objects=%d" % [profile, tier, view, open[0], open[1], open[2]])
				if not output.is_empty():
					root.get_texture().get_image().save_png(output.path_join("%s_%s_noocclusion.png" % [profile, view]))
				root.use_occlusion_culling = true
	# CPU time of the other players' per-frame update (their _process), from the plaza view.
	camera.position = VIEWS.plaza[0]
	camera.look_at(VIEWS.plaza[1])
	await create_timer(0.3).timeout
	var remotes: Array = (game.get("remote_players") as Dictionary).values()
	var total_us := 0
	for _frame in range(120):
		await process_frame
		var begin := Time.get_ticks_usec()
		for remote in remotes:
			remote._process(1.0 / 60.0)
		total_us += Time.get_ticks_usec() - begin
	print("RENDER %s remote_update_us_per_frame=%.0f (10 players)" % [profile, float(total_us) / 120.0])
	print("RENDER %s nodes=%d static_memory_mb=%.1f video_memory_mb=%.1f" % [profile, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	game.free()
	if not forced_tier.is_empty():
		if settings_backup.is_empty():
			DirAccess.remove_absolute(settings_path)
		else:
			var restore := FileAccess.open(settings_path, FileAccess.WRITE)
			restore.store_string(settings_backup)
			restore.close()
	quit()
