extends SceneTree
## The real game script: the pause menu has a PERF TEST button and pressing it measures the running match
## (profile name and quality tier come from the game's own GraphicsManager).

const MAIN := preload("res://scripts/main.gd")

var failures: Array[String] = []
var game


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	OS.set_environment("OXENWAR_OFFLINE", "1") # hermetic: the game never looks for, or joins, the live server
	OS.set_environment("OXENWAR_NO_BOTS", "1") # offline starts at once now, and this test is not about the practice bots
	game = MAIN.new()
	root.add_child(game)
	for frame in range(30):
		await process_frame
	var menu = game.find_child("OxenWarMainMenu", true, false)
	if menu == null:
		failures.append("main menu exists")
		_finish()
		return
	menu.play_requested.emit({"display_name": "Tester", "guest": true, "game_mode": "ffa", "map_index": 0, "launch_action": "quick_match", "profile": {}})
	for frame in range(60):
		await process_frame
	var button := game.find_child("PerfShortcut", true, false) as Button
	_check(button != null, "pause menu has the PERF TEST button")
	_check(game.find_child("PerfProbe", true, false) == null, "the probe does not exist until it is asked for")
	game._start_perf_probe()
	var probe = game.find_child("PerfProbe", true, false)
	_check(probe != null and probe.is_running(), "pressing it starts the probe")
	if probe != null:
		probe.duration = 1.0
		var guard := 0
		while probe.is_running() and guard < 900:
			await process_frame
			guard += 1
		var text := probe.find_child("PerfText", true, false) as TextEdit
		_check(text != null and "profile: Desktop-" in text.text, "report names the profile from the game's quality tier")
		_check(text != null and "gpu:" in text.text and "draw_calls_avg:" in text.text, "report has GPU and draw calls")
	_finish()


func _finish() -> void:
	if is_instance_valid(game):
		for player in game.find_children("*", "AudioStreamPlayer", true, false):
			(player as AudioStreamPlayer).stop()
		game.queue_free()
	for frame in range(4):
		await process_frame
	if failures.is_empty():
		print("Perf probe in game: passed")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
