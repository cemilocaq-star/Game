extends SceneTree
## The tournament town inside the real game script (main.gd): the town is built with the map, the clock follows the
## round timer, kills / streaks reach the right stand, and the stampede picture follows the room snapshot.
const MAIN := preload("res://scripts/main.gd")
const TOWN := preload("res://scripts/ox/ox_town.gd")
const OX := preload("res://scripts/ox/ox_stampede.gd")

var failures := 0
var game


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)


func _remote(peer: int, name: String, team: String) -> Dictionary:
	return {"display_name": name, "position": Vector3(8.0 * peer, 0.0, 0.0), "yaw": 0.5, "pitch": 0.1, "dead": false,
		"team_id": team, "health": 100.0, "kills": peer, "deaths": 0, "score": peer * 10, "equipped_weapon_id": "assault_rifle", "grounded": true}


func _run() -> void:
	OS.set_environment("OXENWAR_OFFLINE", "1") # hermetic: the game never looks for, or joins, the live server
	OS.set_environment("OXENWAR_NO_BOTS", "1") # offline starts at once now, and this test is not about the practice bots
	game = MAIN.new()
	root.add_child(game)
	for frame in range(30):
		await process_frame
	var menu = game.find_child("OxenWarMainMenu", true, false)
	if menu == null:
		_check(false, "the game shows its main menu first")
		quit(1)
		return
	menu.play_requested.emit({"display_name": "Tester", "guest": true, "game_mode": "team_deathmatch", "map_index": 0, "launch_action": "quick_match", "profile": {}})
	for frame in range(60):
		await process_frame
	# No server answers here: take the loading screen's own way out, as a player would with PLAY OFFLINE.
	print("INFO: still on the loading screen after 60 frames: ", game._is_loading)
	if game._is_loading:
		game._loading.skipped.emit()
		for frame in range(10):
			await process_frame
	_check(not game._is_loading, "the loading screen can always be left")
	var town = game._town
	_check(is_instance_valid(town) and town.faces.size() == 4 and town.bell_pivot != null, "the town was built with the map (four dials and a bell)")
	_check(is_instance_valid(town) and town.get_parent() == game and game.map_extras.has(town), "it belongs to the map, so a map rebuild removes it")
	# The clock follows the round timer.
	game.round_left = 95.0
	await process_frame
	await process_frame
	var angles: Array = TOWN.countdown_angles(ceilf(game.round_left)) # the hands tick once a second, like the HUD clock
	_check(absf(-(town.faces[0].long as Node3D).rotation.z - angles[1]) < 0.001, "the long hand shows the seconds left (%.3f / %.3f)" % [-(town.faces[0].long as Node3D).rotation.z, angles[1]])
	# Kills: the killer's team stand reacts, the other one does not.
	game._on_remote_player_state(7, _remote(7, "Killer", "blue"))
	game._on_remote_player_state(8, _remote(8, "Mate", "red"))
	await process_frame
	town.crowd.excitement = {"blue": 0.0, "red": 0.0}
	game._on_kill_feed_received("Killer", "Mate", "ASSAULT RIFLE")
	_check(float(town.crowd.excitement.blue) > 0.4 and float(town.crowd.excitement.red) < 0.05, "a blue kill excites the blue stand only (%s)" % str(town.crowd.excitement))
	town.crowd.excitement = {"blue": 0.0, "red": 0.0}
	game._on_kill_feed_received("THE HERD", "Mate", "OX STAMPEDE")
	_check(float(town.crowd.excitement.blue) > 0.4 and float(town.crowd.excitement.red) > 0.4, "a trampling (no team) makes both stands gasp")
	town.crowd.excitement = {"blue": 0.0, "red": 0.0}
	game._on_killstreak_received("Mate", 5, 100)
	_check(float(town.crowd.excitement.red) > 0.9 and float(town.crowd.excitement.blue) < 0.05, "a red streak sends the red stand wild")
	# The stampede follows the snapshot's meme dictionary, and does not upset the Sunshine event.
	game._sync_sunshine({"kind": "stampede", "serial": 1, "variant": 0, "elapsed": 1.0})
	_check(not is_instance_valid(game._sunshine_fx), "a stampede dictionary does not start the sunshine event")
	game._sync_stampede({"kind": "stampede", "serial": 1, "variant": 0, "elapsed": 1.0})
	_check(is_instance_valid(game._stampede_fx) and game._stampede_fx.variant == 0, "the herd picture starts from the snapshot")
	await process_frame
	game._sync_stampede({"kind": "stampede", "serial": 1, "variant": 0, "elapsed": 5.0})
	_check(absf(game._stampede_fx.time - 5.0) < 0.2, "and follows the server clock")
	game._sync_stampede({})
	await process_frame
	_check(not is_instance_valid(game._stampede_fx), "it goes away when the event ends")
	_check(game.EVENT_NAMES.has("OX_STAMPEDE"), "the HUD knows the event's name")
	# Rebuilding the arena replaces the town instead of stacking a second one.
	var old_town = game._town
	game._rebuild_arena()
	await process_frame
	await process_frame
	var towns := 0
	for child in game.get_children():
		if child.get_script() == TOWN:
			towns += 1
	_check(towns == 1 and is_instance_valid(game._town) and game._town != old_town and not is_instance_valid(old_town), "one fresh town after a rebuild (%d)" % towns)
	game.queue_free()
	await process_frame
	if failures == 0:
		print("PASS: ox town integration (clock follows the round, kills reach the right stand, stampede follows the snapshot)")
	quit(1 if failures > 0 else 0)
