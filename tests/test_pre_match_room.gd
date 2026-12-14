extends SceneTree
## Warm-up, countdown and late joining on the real server room code (physics worlds and player bodies are
## real; only the network transport is replaced): nothing is scored before the match, the countdown
## places and holds players, the match starts from zero, late joiners are protected while they load, the
## competitive rules start from the same countdown, and a next round gets a short one.

const PRE := preload("res://scripts/pre_match.gd")
const COMP := preload("res://scripts/competitive_match.gd")

class Net extends "res://tests/online/network_under_test.gd":
	var broadcasts := 0
	var saved: Array[String] = []

	func _default_prematch_enabled() -> bool:
		return true

	func _broadcast_snapshot(_code: String) -> void:
		pass

	func _broadcast_room_state(_code: String) -> void:
		broadcasts += 1

	func _persist_user_result(user_id: String, _player) -> bool:
		saved.append(user_id)
		return true

var failures: Array[String] = []
var checks := 0
var net: Net


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _run() -> void:
	net = Net.new()
	root.add_child(net)
	net.prematch_enabled = true
	_test_warmup_counts_nothing()
	_test_countdown_and_start()
	_test_late_join()
	_test_leaving_and_disconnecting_in_warmup()
	_test_competitive()
	_test_next_round_after_vote()
	_test_disabled()
	net.free()
	if failures.is_empty():
		print("PASS: pre-match rooms (%d checks): warm-up unscored, countdown, clean start, late join, disconnect, competitive, next round" % checks)
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _clear() -> void:
	for peer in net._server_players.keys():
		net._server_players[peer].queue_free()
	net._server_players.clear()
	net._rooms.clear()
	net._user_rooms.clear()
	net._sessions.clear()
	net._peer_users.clear()
	net._user_peers.clear()
	net.saved.clear()
	for world in net._room_worlds.values():
		if is_instance_valid(world):
			world.queue_free()
	net._room_worlds.clear()


func _join(code: String, peer: int, loaded: bool = true) -> Node:
	var user := "u%d" % peer
	net._peer_users[peer] = user
	net._user_peers[user] = peer
	var player = net._create_server_player(peer, {})
	net._assign_user_to_room(user, peer, code)
	if loaded:
		net._rooms[code].prematch.set_loaded(user)
	return player


func _make_room(code: String, mode: String, count: int) -> Array:
	_clear()
	net._rooms[code] = net._new_room(code, "u31", true, mode)
	var players: Array = []
	for index in range(count):
		players.append(_join(code, 31 + index))
	return players


func _room(code: String) -> Dictionary:
	return net._rooms[code]


func _ready_all(code: String) -> void:
	for user in _room(code).members.keys():
		_room(code).prematch.set_ready(str(user), true)


func _advance(seconds: float) -> void:
	var remaining := seconds
	while remaining > 0.0001:
		var step := minf(0.25, remaining)
		net._server_process_rooms(step)
		remaining -= step


func _test_warmup_counts_nothing() -> void:
	var players := _make_room("WARM01", "ffa", 2)
	var room := _room("WARM01")
	_check(room.has("prematch") and net.room_in_prematch(room), "a new room is in warm-up")
	var clock := float(room.round_left)
	var event_clock := float(room.event_clock)
	_advance(40.0)
	room = _room("WARM01")
	_check(is_equal_approx(float(room.round_left), clock), "the round clock stands still in warm-up")
	_check(str(room.event_id).is_empty() and is_equal_approx(float(room.event_clock), event_clock), "no arena event counts down or starts in warm-up")
	_check(net.room_combat_allowed(room), "weapons can be tried in warm-up")
	_check(not players[0].movement_locked, "warm-up does not lock movement")
	var xp_before: int = players[0].xp
	net._award_xp("WARM01", players[0], 25)
	_check(players[0].xp == xp_before and players[0].match_xp == 0, "no XP in warm-up")
	players[1].spawn_protect_left = 0.0
	players[1].apply_damage(500.0)
	_check(players[1].is_dead, "(setup) a warm-up kill happens")
	_advance(players[1].respawn_left + 0.5)
	_check(not players[1].is_dead, "warm-up brings the fallen back")


func _test_countdown_and_start() -> void:
	var players := _make_room("COUNT1", "demolition", 2)
	players[0].kills = 3
	players[0].score = 300
	players[1].deaths = 2
	_ready_all("COUNT1")
	net.broadcasts = 0
	_advance(0.25)
	var room := _room("COUNT1")
	_check(str(room.prematch.stage) == PRE.STAGE_COUNTDOWN and net.broadcasts > 0, "everybody ready: the countdown is announced")
	_check(players[0].movement_locked and players[1].movement_locked, "players stand still on their spawns for the count")
	_check(not net.room_combat_allowed(room), "no shooting during the count")
	var spot: Vector3 = players[0].global_position
	_advance(PRE.COUNTDOWN_SECONDS)
	room = _room("COUNT1")
	_check(room.prematch.is_live(), "the match is live after the count")
	_check(not players[0].movement_locked and not players[1].movement_locked, "movement is free at the start")
	_check(players[0].kills == 0 and players[0].score == 0 and players[1].deaths == 0, "warm-up numbers are gone at the start")
	_check(players[0].global_position.distance_to(spot) < 0.6, "nobody is moved at GO")
	var clock := float(room.round_left)
	_advance(2.0)
	_check(float(_room("COUNT1").round_left) < clock - 1.5, "the round clock runs in the match")


func _test_late_join() -> void:
	_make_room("LATE01", "ffa", 2)
	_ready_all("LATE01")
	_advance(PRE.COUNTDOWN_SECONDS + 0.5)
	var late = _join("LATE01", 40, false)
	var room := _room("LATE01")
	_check(room.prematch.is_live() and not late.movement_locked and not late.is_dead, "a late joiner drops into the running match")
	_check(is_equal_approx(late.spawn_protect_left, PRE.LATE_JOIN_PROTECT_SECONDS), "protected while loading")
	_check(net._is_loading(room, 40), "and known to be loading (arena events leave them alone)")
	_check(late.kills == 0 and late.match_xp == 0, "with a clean sheet")
	room.prematch.set_loaded("u40")
	net._end_loading_protection(40)
	_check(late.spawn_protect_left <= late.SPAWN_PROTECTION_SECONDS + 0.001 and not net._is_loading(room, 40), "once loaded only the normal protection is left")
	var silent = _join("LATE01", 41, false)
	_advance(PRE.LOAD_TIMEOUT_SECONDS + 0.5)
	# Protection runs down in physics frames, which this test does not step: the timeout itself has to clamp it.
	_check(not net._is_loading(_room("LATE01"), 41) and silent.spawn_protect_left <= silent.SPAWN_PROTECTION_SECONDS + 0.001, "a client that never reports is not protected for ever")


func _test_leaving_and_disconnecting_in_warmup() -> void:
	_make_room("SAVE01", "ffa", 3)
	net._server_remove_from_room("u31")
	_check(net.saved.is_empty(), "leaving a warm-up saves nothing")
	_check(not _room("SAVE01").prematch.has_player("u31"), "and frees the roster")
	net._on_peer_disconnected(32)
	_check(bool(net._sessions["u32"].already_persisted), "a warm-up disconnect will not be saved when the seat expires")
	_check(not _room("SAVE01").prematch.has_player("u32"), "and does not hold the countdown")
	_ready_all("SAVE01")
	_advance(PRE.COUNTDOWN_SECONDS + 0.5)
	_check(_room("SAVE01").prematch.is_live(), "the remaining player can start")
	_check(not bool(net._sessions["u32"].already_persisted) and int(net._sessions["u32"].kills) == 0, "the held seat joins the match clean")
	net._server_remove_from_room("u33")
	_check(net.saved == (["u33"] as Array[String]), "leaving a running match saves as before: %s" % str(net.saved))


func _test_competitive() -> void:
	var players := _make_room("COMP01", "competitive", 1)
	_ready_all("COMP01")
	_advance(10.0)
	_check(str(_room("COMP01").prematch.stage) == PRE.STAGE_WARMUP and str(_room("COMP01").match.phase) == COMP.PHASE_WARMUP, "one team never starts, ready or not")
	players.append(_join("COMP01", 32))
	_advance(1.0)
	_check(str(_room("COMP01").prematch.stage) == PRE.STAGE_WARMUP, "both teams are there but the newcomer is not ready yet")
	_ready_all("COMP01")
	_advance(0.25)
	_check(str(_room("COMP01").prematch.stage) == PRE.STAGE_COUNTDOWN, "both ready: countdown")
	_check(not players[0].movement_locked, "competitive keeps walking free in the count (freeze time comes next)")
	_advance(PRE.COUNTDOWN_SECONDS)
	var room := _room("COMP01")
	_check(str(room.match.phase) == COMP.PHASE_FREEZE and int(room.match.round_no) == 1, "the match begins with round 1 freeze time")
	_check(players[0].money == COMP.START_MONEY and players[1].money == COMP.START_MONEY, "everybody starts on the same money")
	_check(players[0].movement_locked and players[1].movement_locked, "freeze time locks movement")
	players[0].kills = 2
	net._server_remove_from_room("u32")
	net.saved.clear()
	_advance(0.5)
	room = _room("COMP01")
	_check(str(room.match.phase) == COMP.PHASE_WARMUP and str(room.prematch.stage) == PRE.STAGE_WARMUP, "a team emptying goes back to warm-up")
	_check(bool(room.get("carry_stats", false)) and not players[0].movement_locked, "with the played numbers kept")
	players[1] = _join("COMP01", 33)
	_ready_all("COMP01")
	_advance(PRE.COUNTDOWN_SECONDS + 0.5)
	_check(str(_room("COMP01").match.phase) == COMP.PHASE_FREEZE and players[0].kills == 2, "the restarted match keeps them")


func _test_next_round_after_vote() -> void:
	var players := _make_room("NEXT01", "ffa", 2)
	_ready_all("NEXT01")
	_advance(PRE.COUNTDOWN_SECONDS + 0.5)
	net.vote_seconds = 1.0
	_room("NEXT01").round_left = 0.1
	_advance(0.5)
	_check(str(_room("NEXT01").phase) == "voting", "(setup) the round ended into the vote")
	_advance(1.0)
	var room := _room("NEXT01")
	_check(int(room.round_no) == 2 and str(room.prematch.stage) == PRE.STAGE_COUNTDOWN and players[0].movement_locked, "the next round counts down on the spawns")
	_advance(PRE.NEXT_ROUND_COUNTDOWN_SECONDS + 0.25)
	_check(_room("NEXT01").prematch.is_live() and not players[0].movement_locked, "and starts by itself")


func _test_disabled() -> void:
	_clear()
	net.prematch_enabled = false
	var room: Dictionary = net._new_room("OFF001", "u1", true, "ffa")
	_check(not room.has("prematch") and not net.room_in_prematch(room), "with the pre-match off a room plays at once, as before")
	net.prematch_enabled = true
