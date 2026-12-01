extends SceneTree
## XP is granted by the dedicated server: a flat amount per kill, a growing kill-streak bonus,
## more for winning a round, double during the DOUBLE_XP event, and it is capped per match.

const NETWORK_SCRIPT := preload("res://scripts/oxenwar_network.gd")
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	var network := Node.new()
	network.set_script(NETWORK_SCRIPT)
	network.name = "OxenWarNet"
	root.add_child(network)
	var rooms: Dictionary = network.get("_rooms")
	rooms["XPROOM"] = network.call("_new_room", "XPROOM", "u1", true, "ffa", 0)
	var player = network.call("_create_server_player", 21, {}, {})
	player.xp = 100
	player.match_xp = 0

	# A first kill: flat XP, no streak bonus.
	player.kill_streak = 1
	network.call("_award_kill_xp", "XPROOM", player)
	_check(int(player.match_xp) == network.XP_PER_KILL, "first kill gives %d XP (got %d)" % [network.XP_PER_KILL, int(player.match_xp)])
	_check(int(player.xp) == 100 + network.XP_PER_KILL, "the running XP total grows with the match XP")

	# A streak adds a bonus per step, capped.
	player.match_xp = 0
	player.kill_streak = 3
	network.call("_award_kill_xp", "XPROOM", player)
	_check(int(player.match_xp) == network.XP_PER_KILL + 2 * network.XP_STREAK_STEP, "a 3-kill streak adds two bonus steps (got %d)" % int(player.match_xp))
	player.match_xp = 0
	player.kill_streak = 40
	network.call("_award_kill_xp", "XPROOM", player)
	_check(int(player.match_xp) == network.XP_PER_KILL + network.XP_STREAK_MAX_STEPS * network.XP_STREAK_STEP, "the streak bonus is capped (got %d)" % int(player.match_xp))

	# A round win is worth more than taking part.
	player.match_xp = 0
	network.call("_award_xp", "XPROOM", player, network.XP_ROUND_PARTICIPATION)
	var loss_xp := int(player.match_xp)
	player.match_xp = 0
	network.call("_award_xp", "XPROOM", player, network.XP_ROUND_PARTICIPATION + network.XP_ROUND_WIN)
	_check(int(player.match_xp) > loss_xp and loss_xp == network.XP_ROUND_PARTICIPATION, "winning a round gives more XP than losing it")

	# The DOUBLE_XP event doubles every award in that room only.
	player.match_xp = 0
	rooms["XPROOM"].event_id = "DOUBLE_XP"
	network.call("_award_xp", "XPROOM", player, 40)
	_check(int(player.match_xp) == 80, "DOUBLE_XP doubles XP (got %d)" % int(player.match_xp))
	rooms["XPROOM"].event_id = ""
	player.match_xp = 0
	network.call("_award_xp", "XPROOM", player, 40)
	_check(int(player.match_xp) == 40, "no doubling without the event (got %d)" % int(player.match_xp))

	# Nonsense amounts and the per-match cap.
	player.match_xp = 0
	network.call("_award_xp", "XPROOM", player, -50)
	network.call("_award_xp", "XPROOM", player, 0)
	_check(int(player.match_xp) == 0, "zero or negative XP is ignored")
	player.match_xp = network.XP_MATCH_CAP - 10
	network.call("_award_xp", "XPROOM", player, 500)
	_check(int(player.match_xp) == network.XP_MATCH_CAP, "match XP never exceeds the saved cap (got %d)" % int(player.match_xp))
	network.call("_award_xp", "NOROOM", player, 5)
	_check(int(player.match_xp) == network.XP_MATCH_CAP, "an unknown room does not crash")

	if failures.is_empty():
		print("PASS: server XP awards (kill, streak bonus, round win, DOUBLE_XP, cap)")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
