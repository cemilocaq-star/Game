extends SceneTree
## Records the camera story from the real local player in the Citadel (practice mode, first person, HUD on):
## idle, walk, sprint (FOV opens), walk again (FOV settles), jump and land, slide (eye lowers), aim down sights.
## Writes camera_trace.csv (time, FOV, eye height, speed, action) next to the frames.
## Needs a display (xvfb + software GL) and a fixed frame time so the game clock follows the frames:
##   OXENWAR_CAPTURE_DIR=out xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 \
##     --fixed-fps 30 --script tools/qa/record_camera_run.gd
## then: ffmpeg -framerate 30 -i out/video/s_%05d.png -c:v libx264 -pix_fmt yuv420p camera_run.mp4
## 

class OfflineGame extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Camera run"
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
## [start second, action]: what is held from that second on.
const TIMELINE := [
	[0.0, "idle"], [1.0, "walk"], [3.5, "sprint"], [6.0, "walk"], [7.5, "jump"], [8.4, "walk"], [9.5, "slide"],
	[10.6, "walk"], [11.5, "idle"], [12.0, "aim"], [13.5, "idle"], [14.5, "end"],
]

var output := ""
var game: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _action_at(t: float) -> String:
	var current := "idle"
	for entry in TIMELINE:
		if t >= float(entry[0]):
			current = String(entry[1])
	return current


func _hold(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _run() -> void:
	output = OS.get_environment("OXENWAR_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(output.path_join("video"))
	game = OfflineGame.new()
	root.add_child(game)
	await create_timer(1.5).timeout
	var player: CharacterBody3D = game.get("player")
	player.set("_intro_left", 0.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.global_position = Vector3(-54.0, 1.2, -7.0)
	player.rotation.y = -PI * 0.5
	player.velocity = Vector3.ZERO
	await create_timer(0.5).timeout
	var camera: Camera3D = player.get("_camera")
	var trace := FileAccess.open(output.path_join("camera_trace.csv"), FileAccess.WRITE)
	trace.store_line("t,action,fov,eye_y,speed,on_floor")
	var frame := 0
	var jumped := false
	var slid := false
	var last_fov := camera.fov
	var worst := 0.0
	while true:
		var t := float(frame) * DT
		var action := _action_at(t)
		if action == "end":
			break
		_hold("move_forward", action in ["walk", "sprint", "jump", "slide"])
		_hold("sprint", action == "sprint")
		if action == "jump" and not jumped:
			jumped = true
			Input.action_press("jump")
		elif frame % 1 == 0 and Input.is_action_pressed("jump") and (t - 7.5) > 0.1:
			Input.action_release("jump")
		if action == "slide" and not slid:
			slid = true
			Input.action_press("slide")
		elif Input.is_action_pressed("slide") and (t - 9.5) > 0.2:
			Input.action_release("slide")
		player.call("set_touch_aim", action == "aim")
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png(output.path_join("video/s_%05d.png" % frame))
		var flat := Vector2(player.velocity.x, player.velocity.z).length()
		trace.store_line("%.3f,%s,%.3f,%.3f,%.2f,%s" % [t, action, camera.fov, camera.position.y, flat, str(player.is_on_floor())])
		worst = maxf(worst, absf(camera.fov - last_fov))
		last_fov = camera.fov
		if frame % 15 == 0:
			print("CAMREC t=%.1f %-6s fov=%.2f eye_y=%.3f speed=%.2f floor=%s" % [t, action, camera.fov, camera.position.y, flat, str(player.is_on_floor())])
		frame += 1
	print("CAMREC frames=%d largest_fov_step=%.3f deg" % [frame, worst])
	for action in ["move_forward", "sprint", "jump", "slide"]:
		Input.action_release(action)
	trace.close()
	game.free()
	quit()
