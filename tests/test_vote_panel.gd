extends SceneTree
## The next-round vote in the real game script: the time of day follows the server, the vote card appears
## on the results screen, voting sends the chosen option, and the next round closes the results and
## gives the game back. Also the vote card on its own.

const MAIN := preload("res://scripts/main.gd")
const PANEL := preload("res://scripts/ui/vote_panel.gd")

var failures: Array[String] = []
var game
var picked: Array[int] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run_tests() -> void:
	await _test_card()
	await _test_game()
	if failures.is_empty():
		print("PASS: vote card, time of day and next-round flow in the game script")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_card() -> void:
	var host := VBoxContainer.new()
	root.add_child(host)
	var card: Dictionary = PANEL.build(host, func(index: int): picked.append(index))
	var options := [{"map_index": 0, "time_of_day": "day"}, {"map_index": 0, "time_of_day": "night"}, {"map_index": 0, "time_of_day": "sunset"}]
	PANEL.update(card, options, [1, 2, 0], 1, 9.2, "Citadel")
	_check((card.timer as Label).text == "10", "the countdown rounds up (%s)" % (card.timer as Label).text)
	var buttons: Array = card.buttons
	_check("MOONLIT NIGHT" in (buttons[1] as Button).text and "2 VOTES" in (buttons[1] as Button).text and "YOUR VOTE" in (buttons[1] as Button).text, "an option shows its place, count and my vote (%s)" % (buttons[1] as Button).text)
	_check("1 VOTE" in (buttons[0] as Button).text and not "VOTES" in (buttons[0] as Button).text, "singular for one vote")
	(buttons[2] as Button).pressed.emit()
	_check(picked == [2], "pressing an option reports its index")
	PANEL.update(card, options.slice(0, 2), [0, 0], -1, 0.0, "Citadel")
	_check(not (buttons[2] as Button).visible, "options that do not exist are hidden")
	_check((card.timer as Label).text == "0", "the countdown never goes below zero")
	host.queue_free()


func _test_game() -> void:
	OS.set_environment("OXENWAR_OFFLINE", "1") # hermetic: the game never looks for, or joins, the live server
	OS.set_environment("OXENWAR_NO_BOTS", "1") # offline starts at once now, and this test is not about the practice bots
	game = MAIN.new()
	root.add_child(game)
	for frame in range(30):
		await process_frame
	var menu = game.find_child("OxenWarMainMenu", true, false)
	if menu == null:
		failures.append("the game shows its main menu first")
		return
	menu.play_requested.emit({"display_name": "Tester", "guest": true, "game_mode": "ffa", "map_index": 0, "launch_action": "quick_match", "profile": {}})
	for frame in range(60):
		await process_frame

	game._on_network_room_state({"code": "ABCDEF", "phase": "playing", "round_no": 1, "time_of_day": "day", "vote_options": [], "vote_counts": [], "vote_left": 0.0})
	_check(game.graphics.time_of_day == "day", "the room's time of day is applied")
	game._on_network_room_state({"code": "ABCDEF", "phase": "playing", "round_no": 1, "time_of_day": "night", "vote_options": [], "vote_counts": [], "vote_left": 0.0})
	_check(game.graphics.time_of_day == "night", "a new time of day from the server is applied")
	_check(game.graphics.sunlight.light_color.b > game.graphics.sunlight.light_color.r, "night light is moonlight blue")
	game._on_network_room_state({"code": "ABCDEF", "phase": "playing", "round_no": 1, "time_of_day": "day", "vote_options": [], "vote_counts": [], "vote_left": 0.0})

	# The round ends: results appear, the server's vote shows on them.
	game.network.is_authenticated = true # as if signed in, only while the results are built (no packets here)
	game._finish_round()
	game.network.is_authenticated = false
	await process_frame
	_check(game._round_finished and is_instance_valid(game._results_overlay), "the results screen is open")
	_check(not game._vote_panel.is_empty(), "online results carry a vote card")
	var options := [{"map_index": 0, "time_of_day": "day"}, {"map_index": 0, "time_of_day": "night"}, {"map_index": 0, "time_of_day": "overcast"}]
	game._on_network_room_state({"code": "ABCDEF", "phase": "voting", "round_no": 1, "time_of_day": "day", "vote_options": options, "vote_counts": [0, 0, 0], "vote_left": 12.0})
	var first: Button = game._vote_panel.buttons[1]
	_check(first.visible and "NIGHT" in first.text, "the options from the server are listed (%s)" % first.text)
	first.pressed.emit()
	_check(game._my_vote == 1, "pressing an option remembers my vote")
	game._on_network_room_state({"code": "ABCDEF", "phase": "voting", "round_no": 1, "time_of_day": "day", "vote_options": options, "vote_counts": [0, 3, 0], "vote_left": 8.0})
	_check("3 VOTES" in (game._vote_panel.buttons[1] as Button).text, "the counts from the server are shown")

	# The vote ends: round 2 starts in the voted time of day, the results close.
	game._on_network_room_state({"code": "ABCDEF", "phase": "playing", "round_no": 2, "time_of_day": "night", "vote_options": [], "vote_counts": [], "vote_left": 0.0})
	await process_frame
	await process_frame
	_check(not game._round_finished, "round 2 gives the game back")
	_check(game._results_overlay == null, "the results screen is gone")
	_check(game.graphics.time_of_day == "night", "round 2 has the voted time of day")
	_check(game._my_vote == -1 and game._vote_panel.is_empty(), "the vote is reset for the next time")
	_check(not game.player.ui_blocked, "the player can move again")
	game._on_network_room_state({"code": "ABCDEF", "round_left": 0.0, "mode": "ffa", "event_id": "", "event_left": 0.0})
	_check(not game._round_finished, "a stale end-of-round snapshot does not end round 2")
