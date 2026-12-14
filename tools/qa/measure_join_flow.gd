extends SceneTree
## Joins a real dedicated server (run it first: godot --headless --path . -- --server --open) as a guest with the
## real game scene and records what the player goes through: how long the screen is stuck, when the server answers,
## the longest frames around the first spawn, and screenshots on the way. Needs a display (xvfb + GL).
##   OXENWAR_CAPTURE_DIR=<dir> OXENWAR_FLOW_MODE=ffa xvfb-run -a godot --path . --rendering-driver opengl3 \
##     --script tools/qa/measure_join_flow.gd
## Frame times come from this machine's software renderer: they show where the stalls are and how they change, they
## are NOT phone or PC frame rates.

class Game extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Flow"
		set("_use_loading_screen", true) # the real menu path (no such field before the loading screen existed)
		player_profile = {"avatar_color_id": "color_cyan", "outfit_id": "outfit_ghost_ops"}
		launch_as_guest = true
		launch_server_host = OS.get_environment("OXENWAR_FLOW_HOST") if OS.get_environment("OXENWAR_FLOW_HOST") != "" else "127.0.0.1"
		pending_launch_action = "quick_match"
		selected_game_mode = OS.get_environment("OXENWAR_FLOW_MODE") if OS.get_environment("OXENWAR_FLOW_MODE") != "" else "ffa"

	func _send_presence_heartbeat() -> void:
		pass


var output := ""
var game: Node3D
var _start_us := 0
var _last_us := 0
var _frames: Array = [] # [ms since start, frame ms]
var _events: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _now_ms() -> float:
	return float(Time.get_ticks_usec() - _start_us) / 1000.0


func _mark(name: String) -> void:
	if not _events.has(name):
		_events[name] = _now_ms()
		print("FLOW event=%s at_ms=%.0f" % [name, _events[name]])


func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	_frames.append([_now_ms(), float(now - _last_us) / 1000.0])
	_last_us = now
	if game == null or not game.is_inside_tree():
		return
	var network = game.get("network")
	if network != null and network.is_authenticated:
		_mark("authenticated")
	var room_status = game.get("room_status_label")
	if room_status != null and str(room_status.text).begins_with("ROOM "):
		_mark("room_joined")
	if not (game.get("remote_players") as Dictionary).is_empty():
		_mark("other_player_visible")
	var loading := game.find_child("MatchLoadingScreen", true, false)
	if loading != null and (loading as CanvasLayer).visible:
		_mark("loading_screen_shown")
	elif _events.has("loading_screen_shown"):
		_mark("loading_screen_gone")
	var view: Variant = game.get("_match_start")
	if view != null and not str(view.stage).is_empty():
		_mark("stage_" + str(view.stage))


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(file + ".png"))


func _run() -> void:
	output = OS.get_environment("OXENWAR_CAPTURE_DIR")
	if output.is_empty():
		output = "user://flow"
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 720)
	await process_frame
	_start_us = Time.get_ticks_usec()
	_last_us = _start_us
	process_frame.connect(_on_frame)
	game = Game.new()
	game.name = "Main" # RPC paths must match the server's scene (main.tscn)
	root.add_child(game)
	_mark("game_ready_returned")
	await process_frame
	await _save("join_0_first_frame")
	_mark("first_frame")
	var shots := {700.0: "join_1", 2000.0: "join_2", 5000.0: "join_3", 9000.0: "join_4", 7200.0: "join_6_countdown", 11500.0: "join_7_after_go"}
	var ready_at := float(OS.get_environment("OXENWAR_FLOW_READY_AT"))
	if ready_at <= 0.0:
		ready_at = 5500.0
	var readied := false
	var limit := float(OS.get_environment("OXENWAR_FLOW_SECONDS")) * 1000.0
	if limit <= 0.0:
		limit = 10000.0
	while _now_ms() < limit:
		await process_frame
		if not readied and _now_ms() >= ready_at:
			readied = true
			var view: Variant = game.get("_match_start")
			if view != null:
				view.toggle_ready()
				print("FLOW ready_pressed at_ms=%.0f" % _now_ms())
		for at in shots.keys():
			if _now_ms() >= at:
				await _save(str(shots[at]))
				shots.erase(at)
				_last_us = Time.get_ticks_usec() # the screenshot itself is not a game stall
				break
	var worst := 0.0
	var worst_after_room := 0.0
	var stalls := 0
	for entry in _frames:
		worst = maxf(worst, entry[1])
		if _events.has("room_joined") and entry[0] >= _events["room_joined"] and entry[0] < _events["room_joined"] + 4000.0:
			worst_after_room = maxf(worst_after_room, entry[1])
		if entry[1] > 100.0:
			stalls += 1
	var spikes: Array[String] = []
	for entry in _frames:
		if entry[1] > 100.0:
			spikes.append("%.0f@%.0f" % [entry[1], entry[0]])
	print("FLOW spikes_ms_at=%s" % ",".join(spikes))
	print("FLOW worst_frame_ms=%.0f worst_frame_after_room_ms=%.0f frames_over_100ms=%d frames=%d" % [worst, worst_after_room, stalls, _frames.size()])
	print("FLOW nodes=%d static_memory_mb=%.1f video_memory_mb=%.1f" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	await _save("join_5_end")
	quit()
