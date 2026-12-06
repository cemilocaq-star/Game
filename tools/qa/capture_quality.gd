extends SceneTree
## Renders the Citadel at every quality tier from the same three spots and prints the rendering cost the engine
## reports (draw calls, primitives, objects). Draw calls and primitives are what decide phone performance; the
## frame time under software GL is NOT representative of a device and is not reported as a result.
## Needs a display (xvfb + software GL). Set OXENWAR_CAPTURE_DIR. Prints lines "QUALITY <tier> <view> draws=.. prims=.. objects=..".

class OfflineGame extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Quality capture"
		player_profile = {"avatar_color_id": "color_cyan", "outfit_id": "outfit_default"}
		selected_map_index = 0
		pending_launch_action = "practice"

	func _start_multiplayer_client() -> void:
		network = NETWORK_SCRIPT.new()
		network.name = "OxenWarNet"
		add_child(network)

	func _send_presence_heartbeat() -> void:
		pass

const TIERS := ["LOW", "MEDIUM", "HIGH", "ULTRA"]
const VIEWS := {
	"mid": [Vector3(0.0, 1.7, 18.0), Vector3(0.0, 0.5, -8.0)],
	"spawn": [Vector3(-40.0, 1.7, 6.0), Vector3(0.0, 1.0, 0.0)],
	"corner": [Vector3(10.0, 1.7, 36.0), Vector3(30.0, 1.0, 30.0)],
}
var output := ""
var game: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	output = OS.get_environment("OXENWAR_CAPTURE_DIR")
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
	for tier in TIERS:
		game.get("graphics").set_quality(tier)
		await create_timer(0.4).timeout
		for view_name in VIEWS:
			review.position = VIEWS[view_name][0]
			review.look_at(VIEWS[view_name][1])
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			var objects := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
			print("QUALITY %s %s draws=%d prims=%d objects=%d" % [tier, view_name, draws, prims, objects])
			if view_name == "mid":
				root.get_texture().get_image().save_png(output.path_join("quality_%s.png" % tier.to_lower()))
	game.free()
	quit()
