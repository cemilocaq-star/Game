extends SceneTree
## Phase 6 cost probe: draw calls and primitives per frame with and without the tournament town, from the standard
## eye-level views and from the wall. Needs a display (xvfb + GL). Prints one MEASURE line per view.
## Software GL frame times are not representative of a phone, so only the render counters are reported.

class OfflineGame extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Ox capture"
		player_profile = {"avatar_color_id": "color_cyan", "outfit_id": "outfit_default"}
		selected_map_index = 4
		pending_launch_action = "practice"

	func _start_multiplayer_client() -> void:
		network = NETWORK_SCRIPT.new()
		network.name = "OxenWarNet"
		add_child(network)

	func _send_presence_heartbeat() -> void:
		pass


func _initialize() -> void:
	call_deferred("_run")


func _frame_info() -> Array:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	return [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var game := OfflineGame.new()
	root.add_child(game)
	await create_timer(1.0).timeout
	(game.get("player") as Node3D).set("_intro_left", 0.0)
	game.set("active_map_index", 0)
	game.call("_rebuild_arena")
	await create_timer(0.3).timeout
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.far = 400.0
	cam.current = true
	var town: Node3D = game.get("_town")
	var views := {
		"plaza_west": [Vector3(-40.0, 1.7, 6.0), Vector3(-93.0, 17.0, 0.0)],
		"plaza_centre": [Vector3(0.0, 1.7, 18.0), Vector3(0.0, 0.5, -8.0)],
		"wall_west": [Vector3(-30.0, 11.0, 8.0), Vector3(-96.0, 17.0, -6.0)],
		"overview": [Vector3(0.0, 85.0, 80.0), Vector3.ZERO],
	}
	for view_name: String in views:
		cam.position = views[view_name][0]
		cam.look_at(views[view_name][1])
		town.visible = false
		var without: Array = await _frame_info()
		town.visible = true
		var with_town: Array = await _frame_info()
		print("MEASURE %s draw_calls %d -> %d (+%d) primitives %d -> %d (+%d)" % [view_name, without[0], with_town[0], with_town[0] - without[0], without[1], with_town[1], with_town[1] - without[1]])
	var crowd = town.crowd
	print("MEASURE crowd figures=%d triangles_per_figure=%d density=%.1f" % [crowd.figure_count(), crowd.triangles_per_figure(), crowd.density])
	game.free()
	quit()
