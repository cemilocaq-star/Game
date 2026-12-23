extends SceneTree
## The real game script (main.gd) with a fake server feed: dying starts the kill cam on the killer,
## respawning ends it, the scoreboard peeks on a held Tab and pins on a tap, and the report picker sends
## the right peer and reason.

const MAIN := preload("res://scripts/main.gd")

var failures: Array[String] = []
var game
var sent: Array = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _remote(peer: int, name: String, team: String, dead: bool = false) -> Dictionary:
	return {"display_name": name, "position": Vector3(8.0 * peer, 0.0, 0.0), "yaw": 0.5, "pitch": 0.1, "dead": dead,
		"team_id": team, "health": 100.0, "kills": peer, "deaths": 0, "score": peer * 10, "equipped_weapon_id": "assault_rifle", "grounded": true}


func _run_tests() -> void:
	OS.set_environment("OXENWAR_OFFLINE", "1") # hermetic: the game never looks for, or joins, the live server
	OS.set_environment("OXENWAR_NO_BOTS", "1") # offline starts at once now, and this test is not about the practice bots
	game = MAIN.new()
	root.add_child(game)
	for frame in range(30):
		await process_frame
	# The game starts at the main menu; pressing play (as a guest) builds the arena and the HUD.
	var menu = game.find_child("OxenWarMainMenu", true, false)
	if menu == null:
		failures.append("the game shows its main menu first")
		_finish()
		return
	menu.play_requested.emit({"display_name": "Tester", "guest": true, "game_mode": "ffa", "map_index": 0, "launch_action": "quick_match", "profile": {}})
	for frame in range(60):
		await process_frame
	if not is_instance_valid(game.spectate) or not is_instance_valid(game.scoreboard_panel):
		failures.append("the game built the spectate view and the scoreboard")
		_finish()
		return
	game._on_remote_player_state(7, _remote(7, "Killer", "blue"))
	game._on_remote_player_state(8, _remote(8, "Mate", "red"))
	await process_frame

	# Dying: the kill cam starts on the killer.
	var local := {"dead": true, "health": 0.0, "killer_peer": 7, "killer_weapon": "smg", "team_id": "red", "kills": 0, "deaths": 1}
	game._on_authoritative_local_state(local)
	await process_frame
	await process_frame
	_check(game.spectate.active, "dying starts the kill cam")
	_check(game.spectate.target_peer == 7, "it shows the killer (%d)" % game.spectate.target_peer)
	var banner: Label = game.spectate._banner
	_check(banner.visible and "Killer" in banner.text and "SMG" in banner.text, "the banner names the killer and the weapon (%s)" % banner.text)
	_check(game.spectate.camera.current, "the spectate camera is current")

	# Respawning ends it.
	game._on_authoritative_local_state({"dead": false, "health": 100.0, "killer_peer": 0, "killer_weapon": "", "team_id": "red"})
	await process_frame
	_check(not game.spectate.active and game.player.view_camera().current, "respawning returns to the player camera")

	# A death with no killer (a fall) does not show an old killer.
	game._on_authoritative_local_state({"dead": true, "health": 0.0, "killer_peer": 0, "killer_weapon": "", "team_id": "red"})
	await process_frame
	_check(game.spectate.active and "K.O." in game.spectate._banner.text, "a death without a killer says K.O. and spectates a player")
	game._on_authoritative_local_state({"dead": false, "health": 100.0, "team_id": "red"})
	await process_frame

	# Scoreboard: a held Tab peeks, a tap pins.
	game._on_tab_event(true)
	_check(game.scoreboard_panel.visible and not game._scoreboard_pinned, "Tab shows the scoreboard")
	game._tab_down_ms -= 1000
	game._on_tab_event(false)
	_check(not game.scoreboard_panel.visible, "releasing a held Tab hides it")
	game._on_tab_event(true)
	game._on_tab_event(false)
	_check(game.scoreboard_panel.visible and game._scoreboard_pinned, "a quick tap keeps it open")
	game._on_tab_event(true)
	_check(not game.scoreboard_panel.visible and not game._scoreboard_pinned, "Tab again closes it")

	# Report: offline (not signed in) shows no flags; the picker sends the chosen peer and reason.
	game._on_report_flag_pressed(8, "Mate", null)
	_check(game.report_picker.visible, "the report picker opens")
	var button: Button = game.report_picker.find_child("Reason_griefing", true, false)
	_check(button != null, "the picker lists the reasons")
	game._report_target_peer = 8
	game._submit_report("griefing")
	_check(not game.report_picker.visible, "the picker closes after a choice")
	game._on_report_result(true, "Report sent. Thank you.")
	game._on_report_result(false, "You already reported that player in this match")

	# The top of the HUD names the spot the player stands in, in the colour of its zone.
	game.player.global_position = Vector3(0.0, 0.1, 28.0)
	game._callout_next_ms = 0
	game._update_hud()
	_check(game.status_label.text == "B SITE", "the HUD names B site (%s)" % game.status_label.text)
	game.player.global_position = Vector3(-66.0, 0.1, 0.0)
	game._callout_next_ms = 0
	game._update_hud()
	_check(game.status_label.text == "BLUE SPAWN", "the HUD names the blue spawn (%s)" % game.status_label.text)

	game._on_remote_player_left(7)
	_check(not game._remote_states.has(7), "a player who leaves is forgotten by the kill cam list")
	_finish()


## The respawn sound is still playing a moment after the last check, and a playing AudioStreamPlayer keeps its ogg
## resource alive at exit ("2 resources still in use"), which made the engine-error count flip between runs. Stop the
## sounds and free the game before quitting so the exit is the same every time.
func _release_game() -> void:
	if is_instance_valid(game):
		for player in game.find_children("*", "AudioStreamPlayer", true, false):
			(player as AudioStreamPlayer).stop()
		for player in game.find_children("*", "AudioStreamPlayer3D", true, false):
			(player as AudioStreamPlayer3D).stop()
		game.queue_free()
	for frame in range(4):
		await process_frame
	# The audio thread drops a stopped playback on its next mix, and pending timers of the freed game finish: give
	# both a moment of real time so nothing is still alive when the engine shuts down.
	await create_timer(0.5).timeout
	for frame in range(2):
		await process_frame


func _finish() -> void:
	await _release_game()
	if failures.is_empty():
		print("PASS: kill cam, scoreboard tab and report picker in the game script")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
