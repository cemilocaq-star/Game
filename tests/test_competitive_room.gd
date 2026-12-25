extends SceneTree
## The round-based competitive room on the real server code: warm-up, freeze time, the live round,
## round results and money, buying, half-time side swap, match end, late joiners and a team that empties
## out. Players are real server bodies in the room's own physics world; only the network transport
## (RPCs) is replaced, so what is checked is the production room logic, not a copy of it.

const COMP := preload("res://scripts/competitive_match.gd")
const ARENA_LAYOUT := preload("res://scripts/arena_layout.gd")
const WEAPON_CATALOG := preload("res://scripts/weapon_catalog.gd")

class CompNetwork extends "res://tests/online/network_under_test.gd":
	var room_state_broadcasts := 0

	func _broadcast_snapshot(_code: String) -> void:
		pass

	func _broadcast_room_state(_code: String) -> void:
		room_state_broadcasts += 1

var failures: Array[String] = []
var net: CompNetwork


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	net = CompNetwork.new()
	root.add_child(net)
	_test_new_room_shape()
	_test_warmup_needs_both_teams()
	_test_round_flow_and_money()
	_test_buying_rules()
	_test_timeout_and_armed_core()
	_test_halftime_and_match_end()
	_test_late_joiner_and_empty_team()
	_test_other_modes_unchanged()
	net.free()
	if failures.is_empty():
		print("PASS: competitive room warm-up, freeze/live/round-end flow, money, buying, half-time swap, match end, late joiner and team-empty handling")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


## A competitive room with `count` players: peer ids 21.., users "u21".., teams assigned by the server.
func _make_room(code: String, count: int) -> Dictionary:
	net._rooms[code] = net._new_room(code, "u21", true, "competitive")
	for index in range(count):
		_join(code, 21 + index)
	return net._rooms[code]


func _join(code: String, peer: int) -> Node:
	var player = net._create_server_player(peer, {})
	net._assign_user_to_room("u%d" % peer, peer, code)
	return player


## Every test starts from an empty server: rooms, players and physics worlds of the earlier tests would
## otherwise share the same peer ids and be processed twice.
func _clear() -> void:
	for peer in net._server_players.keys():
		net._server_players[peer].queue_free()
	net._server_players.clear()
	net._rooms.clear()
	net._user_rooms.clear()
	net._sessions.clear()
	for world in net._room_worlds.values():
		if is_instance_valid(world):
			world.queue_free()
	net._room_worlds.clear()


func _player(peer: int):
	return net._server_players[peer]


func _room(code: String) -> Dictionary:
	return net._rooms[code]


func _advance(seconds: float) -> void:
	var remaining := seconds
	while remaining > 0.0001:
		var step := minf(0.25, remaining)
		net._server_process_rooms(step)
		remaining -= step


## Runs the room until it is in `phase` (or gives up after `limit` seconds).
func _advance_to_phase(code: String, phase: String, limit: float = 200.0) -> void:
	var elapsed := 0.0
	while str(_room(code).match.phase) != phase and elapsed < limit:
		net._server_process_rooms(0.25)
		elapsed += 0.25


## Makes `winner` win the live round right now through the same field the objective code sets, then lets the
## room process it.
func _force_win(code: String, winner: String) -> void:
	_advance_to_phase(code, COMP.PHASE_LIVE)
	var room := _room(code)
	room.objective_winner_team = winner
	room.objective_result = "TEST WIN"
	net._rooms[code] = room
	net._server_process_rooms(0.1)


func _test_new_room_shape() -> void:
	var room: Dictionary = net._new_room("SHAPE1", "u1", true, "competitive")
	_check(room.has("match") and room.match.phase == COMP.PHASE_WARMUP, "a competitive room carries a match in warm-up")
	_check(net.is_competitive_room(room) and net.is_objective_mode("competitive"), "competitive counts as a competitive, objective room")
	_check(net._sanitize_mode("competitive") == "competitive", "the competitive mode id survives sanitizing")
	_check(not net._new_room("SHAPE2", "u1", true, "demolition").has("match"), "Bomb Rush keeps its single-round rules")
	_check(not net._new_room("SHAPE3", "u1", true, "ffa").has("match"), "free for all has no match")
	_check(net.room_combat_allowed(net._new_room("SHAPE4", "u1", true, "ffa")), "other modes always allow combat")
	_check(is_equal_approx(float(room.round_left), COMP.LIVE_SECONDS), "the round clock shows the live time while waiting")


func _test_warmup_needs_both_teams() -> void:
	_clear()
	var room := _make_room("WARM01", 1)
	var solo = _player(21)
	_check(str(solo.team_id) == "red", "the first player is red")
	_check(solo.money == COMP.MONEY_CAP and solo.owned_weapons.has("pistol") and solo.equipped_weapon_id == "pistol", "warm-up: full bank, free pistol equipped")
	_advance(5.0)
	_check(str(_room("WARM01").match.phase) == COMP.PHASE_WARMUP, "one team alone never starts the match")
	_check(not solo.movement_locked, "warm-up does not lock movement")
	_join("WARM01", 22)
	_check(str(_player(22).team_id) == "blue", "the second player is balanced to blue")
	net.room_state_broadcasts = 0
	_advance(0.3)
	room = _room("WARM01")
	_check(str(room.match.phase) == COMP.PHASE_FREEZE and int(room.match.round_no) == 1, "both teams present: round 1 starts in freeze time")
	_check(net.room_state_broadcasts > 0, "the phase change is broadcast to the room")
	_check(_player(21).money == COMP.START_MONEY and _player(22).money == COMP.START_MONEY, "the match starts everybody on the starting money")
	_check(_player(21).movement_locked and _player(22).movement_locked, "freeze time locks movement")
	_check(not net.room_combat_allowed(room), "no shooting during freeze time")
	_check(_player(21).global_position.distance_to(ARENA_LAYOUT.spawn_position(0, "red", 0)) < 0.5, "the red player stands on the first red spawn")
	_check(_player(22).global_position.distance_to(ARENA_LAYOUT.spawn_position(0, "blue", 0)) < 0.5, "the blue player stands on the first blue spawn")
	_check(float(_player(21).spawn_protect_left) == 0.0, "no spawn protection carries into the round")
	var room_dict: Dictionary = room.match.to_dict()
	_check(room_dict.phase == "freeze" and room_dict.pistol_round, "the dictionary sent to clients says freeze time of a pistol round")


func _test_round_flow_and_money() -> void:
	_clear()
	var room := _make_room("FLOW01", 2)
	_advance_to_phase("FLOW01", COMP.PHASE_FREEZE)
	var red = _player(21)
	var blue = _player(22)
	# Freeze time passes -> live.
	_advance(COMP.FREEZE_SECONDS + 0.5)
	room = _room("FLOW01")
	_check(str(room.match.phase) == COMP.PHASE_LIVE, "freeze time ends in a live round")
	_check(not red.movement_locked and not blue.movement_locked, "a live round lets players move")
	_check(net.room_combat_allowed(room), "a live round allows combat")
	_check(float(room.round_left) > COMP.LIVE_SECONDS - 2.0 and float(room.round_left) <= COMP.LIVE_SECONDS, "the room clock follows the live phase: %.1f" % float(room.round_left))
	# Kill money: an SMG kill pays 600, a sniper kill 100, never above the cap.
	var before: int = red.money
	net._award_kill_money("FLOW01", red, "smg")
	_check(red.money == before + 600, "an SMG kill pays 600")
	net._award_kill_money("FLOW01", red, "bolt")
	_check(red.money == before + 700, "a sniper kill pays 100")
	red.money = COMP.MONEY_CAP - 50
	net._award_kill_money("FLOW01", red, "shotgun")
	_check(red.money == COMP.MONEY_CAP, "kill money stops at the cap")
	red.money = COMP.START_MONEY
	# The only blue player is eliminated before the core is planted: red wins the round.
	blue.spawn_protect_left = 0.0
	blue.apply_damage(1000.0)
	net._server_process_rooms(0.1)
	room = _room("FLOW01")
	_check(str(room.match.phase) == COMP.PHASE_ROUND_END, "an eliminated team ends the round")
	_check(room.match.score_red == 1 and room.match.score_blue == 0, "red has one round")
	_check(red.money == COMP.START_MONEY + COMP.WIN_REWARD, "the winner earns the win reward: %d" % red.money)
	_check(blue.money == COMP.START_MONEY + COMP.LOSS_BASE, "the loser earns the loss bonus: %d" % blue.money)
	_check(not net.room_combat_allowed(room), "no combat between rounds")
	_check(not bool(room.round_finished), "a round end is not a match end")
	# After the pause the next round starts: everybody alive, on spawn, frozen.
	red.money = 2000
	red.owned_weapons["smg"] = true
	red.equipped_weapon_id = "smg"
	_advance(COMP.ROUND_END_SECONDS + 0.5)
	room = _room("FLOW01")
	_check(str(room.match.phase) == COMP.PHASE_FREEZE and int(room.match.round_no) == 2, "round 2 begins")
	_check(not blue.is_dead and blue.health == blue.MAX_HEALTH and not red.is_dead, "everybody is alive again")
	_check(red.owned_weapons.has("smg") and red.equipped_weapon_id == "smg", "a survivor keeps the weapon")
	_check(blue.owned_weapons.size() == 1 and blue.owned_weapons.has("pistol") and blue.equipped_weapon_id == "pistol", "the fallen start with the free pistol")
	_check(red.money == 2000, "money carries over between rounds")
	_check(blue.movement_locked, "round 2 starts frozen")
	_check(blue.global_position.distance_to(ARENA_LAYOUT.spawn_position(0, "blue", 0)) < 0.5, "the fallen player is back on the spawn")


func _test_buying_rules() -> void:
	_clear()
	_make_room("BUY001", 2)
	_advance_to_phase("BUY001", COMP.PHASE_FREEZE)
	var room := _room("BUY001")
	var red = _player(21)
	_check(red.money == 800, "buy tests start from 800")
	_check(net._comp_try_buy(room, red, "smg").begins_with("Not enough money"), "an SMG (1200) is too expensive for 800")
	_check(red.money == 800 and not red.owned_weapons.has("smg"), "a refused purchase changes nothing")
	_check(net._comp_try_buy(room, red, "revolver") == "", "a revolver (600) can be bought")
	_check(red.money == 200 and red.owned_weapons.has("revolver") and red.equipped_weapon_id == "revolver", "it is paid, owned and equipped")
	_check(net._comp_try_buy(room, red, "revolver") == "" and red.money == 200, "owning it already: equip again, no second charge")
	_check(net._comp_try_buy(room, red, "pistol") == "" and red.equipped_weapon_id == "pistol", "the free pistol can be re-equipped")
	_check(net._comp_try_buy(room, red, "nonsense") != "", "an unknown weapon is refused")
	red.is_dead = true
	_check(net._comp_try_buy(room, red, "double_barrel") != "", "the dead cannot buy")
	red.is_dead = false
	# Prices are real: every weapon in the catalog has one and the sniper is the dearest.
	var priciest := 0
	for weapon_id in WEAPON_CATALOG.ORDER:
		_check(WEAPON_CATALOG.PRICES.has(weapon_id), "%s has a price" % weapon_id)
		priciest = maxi(priciest, WEAPON_CATALOG.price(weapon_id))
	_check(WEAPON_CATALOG.price("sniper") == priciest and WEAPON_CATALOG.price("pistol") == 0, "the sniper is the dearest, the pistol is free")
	# A bitmask carries the loadout to the clients and back.
	var mask := WEAPON_CATALOG.owned_mask(red.owned_weapons)
	var restored := WEAPON_CATALOG.owned_from_mask(mask)
	_check(restored.size() == 2 and restored.has("pistol") and restored.has("revolver"), "the owned mask round-trips: %s" % str(restored))
	# Not during a live round.
	_advance(COMP.FREEZE_SECONDS + 0.5)
	room = _room("BUY001")
	red.money = 5000
	_check(net._comp_try_buy(room, red, "assault_rifle") != "" and not red.owned_weapons.has("assault_rifle"), "buying is closed in a live round")
	# Warm-up: free to try everything, the bank refills.
	var warm_room: Dictionary = net._new_room("BUY002", "u30", true, "competitive")
	net._rooms["BUY002"] = warm_room
	var tester = _join("BUY002", 30)
	_check(net._comp_try_buy(warm_room, tester, "sniper") == "" and tester.money == COMP.MONEY_CAP, "warm-up lets you try the sniper and refills the bank")
	_check(net._comp_try_buy(net._new_room("BUY003", "x", true, "ffa"), tester, "smg") != "", "buying exists only in competitive rooms")


func _test_timeout_and_armed_core() -> void:
	_clear()
	_make_room("TIME01", 2)
	_advance_to_phase("TIME01", COMP.PHASE_LIVE)
	_advance(COMP.LIVE_SECONDS + 0.5)
	var room := _room("TIME01")
	_check(str(room.match.phase) == COMP.PHASE_ROUND_END and room.match.score_blue == 1, "the defenders win when time runs out without a plant")
	_check(str(room.match.last_round_winner) == "blue" and "TIME" in str(room.objective_result), "the result says time expired: %s" % str(room.objective_result))
	# An armed core keeps the round going past the clock until it detonates.
	_clear()
	_make_room("TIME02", 2)
	_advance_to_phase("TIME02", COMP.PHASE_LIVE)
	_advance(COMP.LIVE_SECONDS - 1.0)
	room = _room("TIME02")
	room.bomb_planted = true
	room.bomb_site = "A"
	room.bomb_fuse = 3.0
	net._rooms["TIME02"] = room
	_advance(2.0)
	_check(str(_room("TIME02").match.phase) == COMP.PHASE_LIVE, "an armed core outlives the round clock")
	_check(not bool(_room("TIME02").round_finished), "the match is not over because a clock hit zero")
	_advance(2.0)
	room = _room("TIME02")
	_check(str(room.match.phase) == COMP.PHASE_ROUND_END and room.match.score_red == 1, "the detonation gives the attackers the round")
	_check(bool(room.get("comp_planted", false)), "the plant is remembered for the plant bonus")


func _test_halftime_and_match_end() -> void:
	_clear()
	_make_room("HALF01", 2)
	var first_red = _player(21)
	var first_blue = _player(22)
	for index in range(COMP.HALF_ROUNDS):
		_force_win("HALF01", "red")
		_advance_to_phase("HALF01", COMP.PHASE_FREEZE if index < COMP.HALF_ROUNDS - 1 else COMP.PHASE_HALFTIME, 30.0)
	var room := _room("HALF01")
	_check(str(room.match.phase) == COMP.PHASE_HALFTIME, "half-time after round 6: %s" % str(room.match.phase))
	_check(str(first_red.team_id) == "blue" and str(first_blue.team_id) == "red", "the teams swapped colours")
	_check(room.match.score_red == 0 and room.match.score_blue == 6, "the 6-0 follows the first-half attackers to blue")
	_check(first_red.money == COMP.START_MONEY and first_blue.money == COMP.START_MONEY, "banks reset at half-time")
	_check(first_red.owned_weapons.size() == 1 and first_red.equipped_weapon_id == "pistol", "weapons reset at half-time")
	_advance_to_phase("HALF01", COMP.PHASE_FREEZE, 30.0)
	_check(first_red.global_position.distance_to(ARENA_LAYOUT.spawn_position(0, "blue", 0)) < 0.5, "the former attacker spawns on the defenders' side")
	_check(int(_room("HALF01").match.round_no) == COMP.HALF_ROUNDS + 1 and _room("HALF01").match.is_pistol_round(), "round 7 is the second pistol round")
	# Blue (the first-half attackers) wins round 7: the match is over.
	_force_win("HALF01", "blue")
	_advance_to_phase("HALF01", COMP.PHASE_MATCH_END, 30.0)
	_advance(0.5)
	room = _room("HALF01")
	_check(str(room.match.phase) == COMP.PHASE_MATCH_END and str(room.match.match_winner) == "blue", "7 round wins end the match")
	_check(bool(room.round_finished) and str(room.phase) == "voting", "the common match-end handling runs: results and the next-round vote")
	_check(first_red.match_outcome == "win" and first_blue.match_outcome == "loss", "the outcomes follow the team scores: %s / %s" % [first_red.match_outcome, first_blue.match_outcome])
	# After the vote a fresh match starts from warm-up.
	room.vote_left = 0.0
	net._rooms["HALF01"] = room
	_advance(0.3)
	room = _room("HALF01")
	_check(not bool(room.round_finished) and int(room.round_no) == 2, "the vote ended: round_no advanced")
	_check(str(room.match.phase) in [COMP.PHASE_WARMUP, COMP.PHASE_FREEZE] and room.match.score_red == 0 and room.match.score_blue == 0, "a new match starts at 0-0: %s" % str(room.match.phase))


func _test_late_joiner_and_empty_team() -> void:
	_clear()
	_make_room("LATE01", 2)
	_advance_to_phase("LATE01", COMP.PHASE_LIVE)
	var latecomer = _join("LATE01", 23)
	_check(latecomer.is_dead and latecomer.money == COMP.START_MONEY, "somebody joining a live round waits dead with the starting money")
	_check(latecomer.owned_weapons.has("pistol") and latecomer.equipped_weapon_id == "pistol", "the newcomer holds the free pistol")
	_check(_room("LATE01").match.phase == COMP.PHASE_LIVE, "a join does not disturb the round")
	_force_win("LATE01", "red")
	_advance_to_phase("LATE01", COMP.PHASE_FREEZE, 30.0)
	_check(not latecomer.is_dead, "the newcomer plays from the next round")
	# Every blue player leaves: the match cannot go on.
	var room := _room("LATE01")
	var leaving: Array = []
	for uid in room.members.keys():
		if str(_player(int(room.members[uid])).team_id) == "blue":
			leaving.append(uid)
	for uid in leaving:
		var peer := int(room.members[uid])
		_player(peer).queue_free()
		net._server_players.erase(peer)
		room.members.erase(uid)
	net._rooms["LATE01"] = room
	_advance(0.3)
	room = _room("LATE01")
	_check(str(room.match.phase) == COMP.PHASE_WARMUP and room.match.score_red == 0 and room.match.score_blue == 0, "a team with nobody left sends the room back to warm-up")
	for member in net._comp_players(room):
		_check(not member.movement_locked and member.money == COMP.MONEY_CAP, "warm-up unlocks movement and refills the bank")


func _test_other_modes_unchanged() -> void:
	_clear()
	net._rooms["FFA001"] = net._new_room("FFA001", "u40", true, "ffa")
	_join("FFA001", 40)
	var solo = _player(40)
	_check(not solo.movement_locked and solo.money == 0 and solo.owned_weapons.is_empty(), "free-for-all players have no economy and no lock")
	_check(net._respawns_allowed(_room("FFA001")), "free-for-all respawns")
	net._rooms["BOMB01"] = net._new_room("BOMB01", "u41", true, "demolition")
	_check(not net._respawns_allowed(_room("BOMB01")), "Bomb Rush still has no respawns")
	_check(net._respawns_allowed(net._new_room("COMPW1", "u42", true, "competitive")), "competitive warm-up respawns")
	var live_room: Dictionary = net._new_room("COMPL1", "u43", true, "competitive")
	live_room.match.begin_match()
	live_room.match.tick(COMP.FREEZE_SECONDS + 0.1)
	_check(not net._respawns_allowed(live_room), "a live competitive round has no respawns")
