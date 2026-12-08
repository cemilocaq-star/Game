extends SceneTree
## Records the stamina story from the real local player in the Citadel (practice mode, first person, HUD on):
## sprint with the key held, the bar empties and turns red, the sprint stops by itself, the player keeps walking
## while the key is still held, the bar refills to the notch and the sprint comes back.
## Needs a display (xvfb + software GL) and a fixed frame time so the game clock follows the frames:
##   OXENWAR_CAPTURE_DIR=out xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 \
##     --fixed-fps 30 --script tools/qa/record_stamina_run.gd
## then: ffmpeg -framerate 30 -i out/video/s_%05d.png -c:v libx264 -pix_fmt yuv420p stamina_run.mp4
## Prints STAMINAREC lines (time, speed, stamina, exhausted) once per second so the video can be checked by numbers.

class OfflineGame extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Stamina run"
		player_profile = {"avatar_color_id": "color_cyan", "outfit_id": "outfit_default"}
		selected_map_index = 0
		pending_launch_action = "practice"

	func _start_multiplayer_client() -> void:
		network = NETWORK_SCRIPT.new()
		network.name = "OxenWarNet"
		add_child(network)

	func _send_presence_heartbeat() -> void:
		pass

const DT := 1.0 / 30.0
const SECONDS := 15.0

var output := ""
var game: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	output = OS.get_environment("OXENWAR_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(output.path_join("video"))
	game = OfflineGame.new()
	root.add_child(game)
	await create_timer(1.5).timeout
	var player: CharacterBody3D = game.get("player")
	player.set("_intro_left", 0.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Start on the longest obstacle-free lane (z = -7, 109 m, found with a sphere sweep) facing east (forward is -Z of the body; yaw -90 degrees looks along +X).
	player.global_position = Vector3(-54.0, 1.2, -7.0)
	player.rotation.y = -PI * 0.5
	player.velocity = Vector3.ZERO
	await create_timer(0.5).timeout
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var frames := int(SECONDS / DT)
	var last_report := -1
	for frame in range(frames):
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png(output.path_join("video/s_%05d.png" % frame))
		var second := int(float(frame) * DT)
		if second != last_report:
			last_report = second
			print("STAMINAREC t=%d speed=%.2f stamina=%.1f exhausted=%s x=%.1f" % [second, Vector2(player.velocity.x, player.velocity.z).length(), float(player.get("stamina")), str(player.get("stamina_model").exhausted), player.global_position.x])
	Input.action_release("move_forward")
	Input.action_release("sprint")
	game.free()
	quit()
