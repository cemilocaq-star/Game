extends SceneTree
## Phase 6 evidence: renders the Citadel with the tournament town (tribune crowd, clock tower, bell, crests) and the
## OX STAMPEDE. Needs a display (xvfb + software GL). Set OXENWAR_CAPTURE_DIR.
##   OXENWAR_SHOTS = "world" (stills), "stampede" (frame sequence, OXENWAR_FPS default 15), or both ("world,stampede")
## The still views use the same cameras as the "before" captures of tools/qa/capture_maps.gd so they compare 1:1.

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

const OX := preload("res://scripts/ox/ox_stampede.gd")
const FX := preload("res://scripts/ox/ox_stampede_fx.gd")

var output := ""
var game: Node3D
var review: Camera3D


func _initialize() -> void:
	call_deferred("_run")


func _save(file_name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.save_png(output.path_join(file_name + ".png")) != OK:
		push_error("Capture failed: " + file_name)
		quit(1)
	print("CAPTURE " + file_name)


func _look(from: Vector3, to: Vector3) -> void:
	review.position = from
	review.look_at(to)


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
	game.set("active_map_index", 0)
	game.call("_rebuild_arena")
	await create_timer(0.3).timeout
	review = Camera3D.new()
	game.add_child(review)
	review.far = 400.0
	review.current = true
	var shots := OS.get_environment("OXENWAR_SHOTS")
	if shots.is_empty():
		shots = "world"
	var town: Node3D = game.get("_town")
	if town == null:
		push_error("The town was not built")
		quit(1)
		return
	if shots.contains("crowdclose"):
		_look(Vector3(-76.0, 14.0, 5.0), Vector3(-97.0, 16.5, 3.0))
		await _save("crowd_close_blue")
		_look(Vector3(76.0, 14.0, 5.0), Vector3(97.0, 16.5, 3.0))
		await _save("crowd_close_red")
	if shots.contains("world"):
		await _world(town)
	if shots.contains("stampede"):
		await _stampede(town)
	game.free()
	quit()


func _world(town: Node3D) -> void:
	# Same cameras as capture_maps.gd, so these compare 1:1 with the "before" images.
	_look(Vector3(0.0, 85.0, 80.0), Vector3.ZERO)
	await _save("after_overview")
	var views := [
		[Vector3(-40.0, 1.7, 6.0), Vector3(0.0, 1.0, 0.0)],
		[Vector3(0.0, 1.7, 18.0), Vector3(0.0, 0.5, -8.0)],
		[Vector3(10.0, 1.7, 36.0), Vector3(30.0, 1.0, 30.0)],
		[Vector3(0.0, 1.7, 0.0), Vector3(0.0, 0.0, 12.0)],
	]
	for i in range(views.size()):
		_look(views[i][0], views[i][1])
		await _save("after_eye_%d" % i)
	# The tribune from the plaza and from the wall: calm, then cheering.
	_look(Vector3(-44.0, 1.7, 12.0), Vector3(-93.0, 17.0, 6.0))
	await _save("tribune_calm")
	town.kill("blue")
	town.streak("blue")
	town.crowd.step(0.5)
	await _save("tribune_cheer")
	_look(Vector3(-30.0, 11.0, 8.0), Vector3(-96.0, 17.0, -6.0))
	await _save("tribune_from_wall")
	_look(Vector3(40.0, 1.7, 6.0), Vector3(93.0, 17.0, 0.0))
	await _save("tribune_red_side")
	# The clock tower and its crest, at three times, and the bell.
	_look(Vector3(0.0, 8.5, -10.0), Vector3(0.0, 11.0, -19.5))
	town.set_countdown(272.0)
	await _save("clock_4m32")
	town.set_countdown(95.0)
	await _save("clock_1m35")
	_look(Vector3(-12.0, 8.9, 12.5), Vector3(-23.7, 8.5, 12.5))
	town.toll(1)
	town.step(0.7)
	await _save("bell_swinging")
	# A round win: the wave along the red stand.
	town.round_end("red")
	town.crowd.step(2.2)
	_look(Vector3(30.0, 11.0, 8.0), Vector3(96.0, 17.0, -6.0))
	await _save("tribune_wave")


func _stampede(town: Node3D) -> void:
	var fps := float(OS.get_environment("OXENWAR_FPS")) if not OS.get_environment("OXENWAR_FPS").is_empty() else 15.0
	var fx := FX.new()
	game.add_child(fx)
	var variant := 1
	fx.sync_state({"kind": "stampede", "serial": 1, "variant": variant, "elapsed": 0.0})
	fx.set_process(false)
	var frames := int(OX.total_time() * fps)
	var video_dir := output.path_join("stampede_frames")
	DirAccess.make_dir_recursive_absolute(video_dir)
	var lane_x: float = OX.LANES[OX.lane_index(variant)].x
	for frame in range(frames):
		var t := float(frame) / fps
		fx.apply_time(t)
		town.step(1.0 / fps)
		# A raised camera behind the end the herd runs toward, looking up the avenue; it drifts forward as the herd arrives.
		var dir := OX.direction(variant)
		var end_z: float = OX.LANES[OX.lane_index(variant)].z1 if dir > 0.0 else OX.LANES[OX.lane_index(variant)].z0
		var drift := clampf((t - OX.WARNING) / OX.run_time(), 0.0, 1.0)
		_look(Vector3(lane_x + 3.0 + 3.0 * drift, 7.5 - 3.0 * drift, end_z + (9.0 - 7.0 * drift) * dir), Vector3(lane_x, 0.8, end_z - (22.0 - 8.0 * drift) * dir))
		await _save("stampede_frames/f_%03d" % frame)
