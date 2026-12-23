extends SceneTree
## The real game script offline (no server): after play the practice bots start, appear as remote avatars, the
## player's shots are judged by them, dying shows the kill cam on the bot that killed, and an online room stops them.

const MAIN := preload("res://scripts/main.gd")

var failures: Array[String] = []
var game


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


## Lets the game run until `condition` holds (at most 5 s); the checks after it report a failure.
func _wait_for(condition: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await physics_frame
		await process_frame


func _finish() -> void:
	if failures.is_empty():
		print("PASS: practice integration (bots start offline, avatars, scoreboard, kill cam, stop on online room)")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _run() -> void:
	OS.set_environment("OXENWAR_OFFLINE", "1") # hermetic: the game never looks for, or joins, the live server
	game = MAIN.new()
	root.add_child(game)
	for frame in range(30):
		await process_frame
	var menu = game.find_child("OxenWarMainMenu", true, false)
	if menu == null:
		failures.append("the game shows its main menu first")
		_finish()
		return
	menu.play_requested.emit({"display_name": "Tester", "guest": true, "game_mode": "ffa", "map_index": 0, "launch_action": "practice", "profile": {}})
	var waited := 0
	while waited < 1500 and not is_instance_valid(game._practice):
		await process_frame
		waited += 1
	_check(is_instance_valid(game._practice), "practice bots start offline (waited %d frames)" % waited)
	if not is_instance_valid(game._practice):
		_finish()
		return
	for frame in range(120):
		await process_frame
	var bots = game._practice
	_check(bots.bots.size() == 7 and game.remote_players.size() == 7, "7 bot avatars exist (%d remote players)" % game.remote_players.size())
	_check(game.match_stats.size() == 8, "the scoreboard lists the player and 7 bots (%d)" % game.match_stats.size())
	_check(game.player.global_position.x < -55.0, "the player is in the blue spawn (%s)" % str(game.player.global_position))
	_check(game.player.health >= 99.0 and not game.player.is_dead, "the player starts healthy")
	# Kill the player: an enemy bot shoots from close range.
	var enemy = bots.bots[3]
	enemy.protect_left = 0.0
	bots.player_fighter.protect_left = 0.0
	enemy.pos = bots._ground(game.player.global_position + Vector3(6.0, 0.0, 0.0))
	bots._damage(bots.player_fighter, 1000.0, enemy, false, "assault_rifle")
	# The bots publish on physics ticks, which do not keep step with the frames of a headless run.
	await _wait_for(func(): return game.player.is_dead and game.spectate.active)
	_check(game.player.is_dead, "the player dies when the bots' damage kills them")
	_check(game.spectate.active and game.spectate.target_peer == enemy.id, "the kill cam follows the bot that killed (target %d)" % game.spectate.target_peer)
	_check(game.match_stats[0].deaths == 1, "the scoreboard counts the death")
	# Respawn.
	bots.player_fighter.respawn_left = 0.01
	await _wait_for(func(): return not game.player.is_dead and game.player.health > 99.0)
	_check(not game.player.is_dead and game.player.health > 99.0, "the player respawns after the delay")
	# The difficulty buttons in the pause menu change the running bots and are remembered.
	var saved_level := str(game.USER_SETTINGS.read_value("practice", "bot_level", "normal"))
	game._toggle_pause_menu()
	var box = game.pause_menu.find_child("BotLevel", true, false)
	var hard = game.pause_menu.find_child("BotLevel_hard", true, false)
	_check(box != null and box.visible and hard != null, "the pause menu offers the bot difficulty while practicing")
	if hard != null:
		hard.button_pressed = true
		hard.pressed.emit()
		_check(bots.level == "hard", "HARD applies to the running bots (%s)" % bots.level)
		_check(str(game.USER_SETTINGS.read_value("practice", "bot_level", "")) == "hard", "the difficulty is saved")
	game._toggle_pause_menu()
	game.USER_SETTINGS.write_value("practice", "bot_level", saved_level)
	# An online room appears (late connection): the bots leave.
	game._apply_prematch({"code": "ABCDE", "members": []})
	await process_frame
	_check(not is_instance_valid(game._practice), "an online room stops the practice")
	_check(game.remote_players.is_empty(), "the bot avatars are removed (%d left)" % game.remote_players.size())
	_finish()
