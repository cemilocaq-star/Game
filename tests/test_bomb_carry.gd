extends SceneTree
## Server-authoritative Energy Core carry (IP-3): carry, drop, pick-up, plant by the carrier only, drop on death /
## disconnect / team change, phase and mode guards, the same rules through the real request handlers of
## oxenwar_network.gd, and a seeded fuzz of requests, peers and player states that checks the invariants after
## every operation. There are no bots in this project (nothing under scripts/ spawns server-side AI players), so
## the round is played by real peers only; the same functions would serve a bot because they only see
## `team_id`, `is_dead` and `global_position`.

const NETWORK_SCRIPT := preload("res://scripts/oxenwar_network.gd")
const BOMB_CARRY := preload("res://scripts/objective/bomb_carry.gd")
const ARENA_LAYOUT := preload("res://scripts/arena_layout.gd")
const COMPETITIVE_MATCH := preload("res://scripts/competitive_match.gd")
var SITE_A: Vector3 = ARENA_LAYOUT.objective_site(4, "A") + Vector3(0.0, 1.5, 0.0)
const CODE := "BC234C"
const STEP := 0.1

var failures: Array[String] = []
var checks := 0
var network: Node


class FakePlayer extends RefCounted:
	var team_id := ""
	var is_dead := false
	var global_position := Vector3.ZERO

	func _init(team: String, position: Vector3) -> void:
		team_id = team
		global_position = position


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


## Peers 1..n in order; `mode` "demolition" (single round) or "competitive".
func _room(players: Array, mode: String = "demolition") -> Dictionary:
	var room: Dictionary = network.call("_new_room", CODE, "owner-1", false, mode)
	var server_players := {}
	var members := {}
	var users := {}
	var rooms := {}
	for index in range(players.size()):
		var peer := index + 1
		server_players[peer] = players[index]
		members["user-%d" % peer] = peer
		users[peer] = "user-%d" % peer
		rooms["user-%d" % peer] = CODE
	room.members = members
	if room.has("match"):
		room.match.phase = COMPETITIVE_MATCH.PHASE_LIVE
	network.set("_server_players", server_players)
	network.set("_peer_users", users)
	network.set("_user_rooms", rooms)
	network.get("_rooms")[CODE] = room
	return room


func _tick(room: Dictionary, seconds: float = STEP) -> Dictionary:
	var remaining := seconds
	while remaining > 0.0001:
		var delta := minf(STEP, remaining)
		room = network.call("_server_step_objective", CODE, room, delta)
		remaining -= delta
	network.get("_rooms")[CODE] = room
	return room


func _room_now() -> Dictionary:
	return network.get("_rooms")[CODE]


func _players() -> Dictionary:
	return network.get("_server_players")


func _interact(peer: int) -> void:
	network.call("_objective_interact_for", peer)


func _drop(peer: int) -> void:
	network.call("_objective_drop_for", peer)


func _run() -> void:
	network = Node.new()
	network.set_script(NETWORK_SCRIPT)
	network.set("_rooms", {})

	_test_assignment()
	_test_only_the_carrier_plants()
	_test_forged_plant_is_cancelled()
	_test_death_drops_and_pickup()
	_test_pickup_guards()
	_test_disconnect_and_team_change()
	_test_explicit_drop()
	_test_phase_and_mode_guards()
	_test_planted_clears_carry()
	_test_client_snapshot_sanitizer()
	_test_fuzz()

	network.free()
	if failures.is_empty():
		print("PASS: bomb carry (%d checks): assignment, carrier-only plant, drop on death/disconnect/team change, pick-up guards, phase guards, snapshot sanitiser, fuzz invariants" % checks)
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_assignment() -> void:
	var room := _room([FakePlayer.new("blue", Vector3.ZERO), FakePlayer.new("red", Vector3(1, 0, 0)), FakePlayer.new("red", Vector3(2, 0, 0))])
	BOMB_CARRY.assign(room, _players())
	_check(BOMB_CARRY.carrier(room) == 2, "the lowest-numbered living attacker carries the core at round start (got %d)" % BOMB_CARRY.carrier(room))
	_check(not BOMB_CARRY.is_dropped(room), "nothing is dropped at round start")
	_players()[2].is_dead = true
	BOMB_CARRY.assign(room, _players())
	_check(BOMB_CARRY.carrier(room) == 3, "a dead attacker is skipped")
	_players()[3].is_dead = true
	BOMB_CARRY.assign(room, _players())
	_check(BOMB_CARRY.carrier(room) == 0, "no living attacker means no carrier")
	var empty := _room([FakePlayer.new("blue", Vector3.ZERO)])
	room = _tick(empty)
	_check(BOMB_CARRY.carrier(room) == 0 and not BOMB_CARRY.is_dropped(room), "defenders alone never get the core")
	# A room that never had an assignment hands it out on its first tick.
	var late := _room([FakePlayer.new("red", Vector3(5, 0, 5))])
	late = _tick(late)
	_check(BOMB_CARRY.carrier(late) == 1, "the first tick hands the core to the only attacker")
	_check(BOMB_CARRY.public_state(late).keys().size() == 3, "the clients get exactly carrier / dropped / position")


func _test_only_the_carrier_plants() -> void:
	var room := _room([FakePlayer.new("red", SITE_A), FakePlayer.new("red", SITE_A + Vector3(1, 0, 0)), FakePlayer.new("blue", Vector3(30, 0, 30))])
	BOMB_CARRY.assign(room, _players())
	_check(BOMB_CARRY.carrier(room) == 1, "peer 1 carries")
	_interact(2)
	room = _room_now()
	_check(str(room.objective_action) == "" and int(room.objective_interactor) == 0, "a second attacker next to the site cannot start a plant")
	_interact(3)
	_check(str(_room_now().objective_action) == "", "a defender cannot start a plant")
	_interact(1)
	room = _room_now()
	_check(str(room.objective_action) == "plant_a" and int(room.objective_interactor) == 1, "the carrier starts the plant")
	room = _tick(room, 3.2)
	_check(bool(room.bomb_planted) and str(room.bomb_site) == "A", "the carrier's plant completes")
	_check(BOMB_CARRY.carrier(room) == 0 and not BOMB_CARRY.is_dropped(room), "the carry state is cleared once planted")


func _test_forged_plant_is_cancelled() -> void:
	var room := _room([FakePlayer.new("red", SITE_A), FakePlayer.new("red", SITE_A)])
	BOMB_CARRY.assign(room, _players())
	# State forged as if a non-carrier had been accepted (what a bug elsewhere could leave behind).
	room.objective_interactor = 2
	room.objective_action = "plant_a"
	room.objective_progress = 0.0
	room = _tick(room, 3.5)
	_check(not bool(room.bomb_planted), "a plant by somebody who is not the carrier never completes")
	_check(int(room.objective_interactor) == 0, "the forged plant is cancelled")


func _test_death_drops_and_pickup() -> void:
	var room := _room([FakePlayer.new("red", Vector3(10, 0, 10)), FakePlayer.new("red", Vector3(11, 0, 10)), FakePlayer.new("blue", Vector3(10.5, 0, 10))])
	BOMB_CARRY.assign(room, _players())
	room = _tick(room)
	_players()[1].is_dead = true
	room = _tick(room)
	_check(BOMB_CARRY.is_dropped(room) and BOMB_CARRY.carrier(room) == 0, "the carrier's death drops the core")
	_check((room.bomb_drop_position as Vector3).distance_to(Vector3(10, 0, 10)) < 0.01, "it drops where the carrier died")
	room = _tick(room, 2.0)
	_check(BOMB_CARRY.is_dropped(room), "an unclaimed core stays where it fell")
	_interact(3)
	_check(BOMB_CARRY.is_dropped(_room_now()), "a defender cannot pick it up")
	_interact(1)
	_check(BOMB_CARRY.is_dropped(_room_now()), "a dead attacker cannot pick it up")
	_interact(2)
	room = _room_now()
	_check(BOMB_CARRY.carrier(room) == 2 and not BOMB_CARRY.is_dropped(room), "a living attacker in range picks it up")


func _test_pickup_guards() -> void:
	var room := _room([FakePlayer.new("red", Vector3(0, 0, 0)), FakePlayer.new("red", Vector3(40, 0, 0))])
	BOMB_CARRY.assign(room, _players())
	_players()[1].is_dead = true
	room = _tick(room)
	_interact(2)
	_check(BOMB_CARRY.is_dropped(_room_now()), "too far away (40 m): no pick-up")
	_players()[2].global_position = Vector3(BOMB_CARRY.PICKUP_RANGE + 0.3, 0, 0)
	_interact(2)
	_check(BOMB_CARRY.is_dropped(_room_now()), "just outside the pick-up range: no pick-up")
	_players()[2].global_position = Vector3(BOMB_CARRY.PICKUP_RANGE - 0.3, 0, 0)
	_interact(2)
	_check(BOMB_CARRY.carrier(_room_now()) == 2, "just inside the pick-up range: picked up")
	_interact(2)
	_check(BOMB_CARRY.carrier(_room_now()) == 2, "interacting again changes nothing")


func _test_disconnect_and_team_change() -> void:
	var room := _room([FakePlayer.new("red", Vector3(3, 0, 4)), FakePlayer.new("red", Vector3(50, 0, 0))])
	BOMB_CARRY.assign(room, _players())
	room = _tick(room)
	_players().erase(1) # the connection dropped: the player node is gone
	room.members.erase("user-1")
	room = _tick(room)
	_check(BOMB_CARRY.is_dropped(room), "a disconnect drops the core")
	_check((room.bomb_drop_position as Vector3).distance_to(Vector3(3, 0, 4)) < 0.01, "at the carrier's last server position")
	var swap := _room([FakePlayer.new("red", Vector3(1, 0, 1)), FakePlayer.new("blue", Vector3(30, 0, 30))])
	BOMB_CARRY.assign(swap, _players())
	_players()[1].team_id = "blue" # half-time swap
	swap = _tick(swap)
	_check(BOMB_CARRY.is_dropped(swap) and BOMB_CARRY.carrier(swap) == 0, "a carrier who changes team drops the core")
	var left := _room([FakePlayer.new("red", Vector3(1, 0, 1)), FakePlayer.new("red", Vector3(2, 0, 1))])
	BOMB_CARRY.assign(left, _players())
	left.members.erase("user-1") # left the room but the player node lingers
	left = _tick(left)
	_check(BOMB_CARRY.carrier(left) != 1, "a player who is no longer a member of the room does not keep the core")


func _test_explicit_drop() -> void:
	var room := _room([FakePlayer.new("red", Vector3(7, 0, 7)), FakePlayer.new("red", Vector3(8, 0, 7))])
	BOMB_CARRY.assign(room, _players())
	_drop(2)
	_check(BOMB_CARRY.carrier(_room_now()) == 1, "a non-carrier cannot drop the core")
	_drop(99)
	_drop(-3)
	_drop(0)
	_check(BOMB_CARRY.carrier(_room_now()) == 1, "unknown peers cannot drop it")
	room = _room_now()
	room.objective_interactor = 1
	room.objective_action = "plant_a"
	room.objective_progress = 1.0
	network.get("_rooms")[CODE] = room
	_drop(1)
	room = _room_now()
	_check(BOMB_CARRY.is_dropped(room) and BOMB_CARRY.carrier(room) == 0, "the carrier can drop it")
	_check(int(room.objective_interactor) == 0 and float(room.objective_progress) == 0.0, "dropping cancels a plant in progress")
	_check((room.bomb_drop_position as Vector3).distance_to(Vector3(7, 0, 7)) < 0.01, "it lands where the carrier stood")


func _test_phase_and_mode_guards() -> void:
	var comp := _room([FakePlayer.new("red", Vector3(1, 0, 1)), FakePlayer.new("red", Vector3(1.5, 0, 1))], "competitive")
	BOMB_CARRY.assign(comp, _players())
	_players()[1].is_dead = true
	comp = _tick(comp)
	_check(BOMB_CARRY.is_dropped(comp), "competitive: the core dropped")
	comp.match.phase = COMPETITIVE_MATCH.PHASE_FREEZE
	network.get("_rooms")[CODE] = comp
	_interact(2)
	_check(BOMB_CARRY.is_dropped(_room_now()), "freeze time: no pick-up")
	comp.match.phase = COMPETITIVE_MATCH.PHASE_LIVE
	var ffa := _room([FakePlayer.new("red", Vector3.ZERO), FakePlayer.new("red", Vector3(1, 0, 0))], "ffa")
	ffa.bomb_carrier = 1
	network.get("_rooms")[CODE] = ffa
	_drop(1)
	_check(BOMB_CARRY.carrier(_room_now()) == 1 and not BOMB_CARRY.is_dropped(_room_now()), "other modes ignore the drop request")
	var finished := _room([FakePlayer.new("red", Vector3.ZERO), FakePlayer.new("red", Vector3(1, 0, 0))])
	BOMB_CARRY.assign(finished, _players())
	finished.round_finished = true
	network.get("_rooms")[CODE] = finished
	_drop(1)
	_check(BOMB_CARRY.carrier(_room_now()) == 1, "a finished round ignores a drop request")


func _test_planted_clears_carry() -> void:
	var room := _room([FakePlayer.new("red", SITE_A), FakePlayer.new("red", SITE_A)])
	BOMB_CARRY.assign(room, _players())
	room.bomb_planted = true
	room = _tick(room)
	_check(BOMB_CARRY.carrier(room) == 0 and not BOMB_CARRY.is_dropped(room), "planted: nobody carries and nothing lies on the ground")
	_interact(2)
	_check(BOMB_CARRY.carrier(_room_now()) == 0, "an attacker cannot pick up a planted core")


func _test_client_snapshot_sanitizer() -> void:
	var bad := [
		{}, {"carrier": "7", "dropped": "yes", "position": "nope"}, {"carrier": 1.5, "dropped": 1, "position": Vector3(INF, 0, 0)},
		{"carrier": [1], "dropped": [], "position": Vector3(NAN, 0, 0)}, {"carrier": null, "dropped": null, "position": null},
		{"carrier": 9223372036854775807, "dropped": true, "position": Vector3(1e30, 1e30, 1e30)}, {"unexpected": 1, "carrier": -5},
	]
	for entry in bad:
		var clean: Dictionary = network.call("_sanitize_carry", entry)
		_check(clean.keys().size() == 3 and clean.carrier is int and clean.dropped is bool and clean.position is Vector3 and (clean.position as Vector3).is_finite(), "malformed carry %s is reduced to safe types" % str(entry))
	var good: Dictionary = network.call("_sanitize_carry", {"carrier": 4, "dropped": false, "position": Vector3(1, 2, 3)})
	_check(int(good.carrier) == 4 and good.position == Vector3(1, 2, 3), "a well-formed carry passes through")


## 3000 random operations: requests from valid, unknown and absurd peers, deaths, team changes, disconnects, NaN
## positions, phase changes, ticks. After every operation the invariants must hold.
func _test_fuzz() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260218
	var violations := 0
	var first := ""
	for run in range(6):
		var players: Array = []
		for i in range(rng.randi_range(1, 6)):
			players.append(FakePlayer.new("red" if rng.randf() < 0.6 else "blue", Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6))))
		var room := _room(players, "competitive" if run % 2 == 0 else "demolition")
		BOMB_CARRY.assign(room, _players())
		for op in range(500):
			var peers := _players().keys()
			var peer: int = [0, -1, 7, 2147483647, -2147483648, 99999][rng.randi_range(0, 5)] if rng.randf() < 0.25 or peers.is_empty() else int(peers[rng.randi_range(0, peers.size() - 1)])
			match rng.randi_range(0, 9):
				0, 1:
					_interact(peer)
				2:
					_drop(peer)
				3:
					if _players().has(peer):
						_players()[peer].is_dead = not bool(_players()[peer].is_dead)
				4:
					if _players().has(peer):
						_players()[peer].team_id = ["red", "blue", "", "spectator"][rng.randi_range(0, 3)]
				5:
					if _players().has(peer) and rng.randf() < 0.3:
						_players().erase(peer)
						if rng.randf() < 0.5:
							(_room_now().members as Dictionary).erase("user-%d" % peer)
				6:
					if _players().has(peer):
						var weird: Vector3 = [Vector3(NAN, 0, 0), Vector3(INF, 0, 0), Vector3(0, -9999, 0), Vector3(1e20, 0, 0)][rng.randi_range(0, 3)] if rng.randf() < 0.3 else Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6))
						_players()[peer].global_position = weird
				7:
					var r := _room_now()
					if r.has("match"):
						r.match.phase = [COMPETITIVE_MATCH.PHASE_LIVE, COMPETITIVE_MATCH.PHASE_FREEZE][rng.randi_range(0, 1)]
				8:
					var r2 := _room_now()
					r2.bomb_planted = rng.randf() < 0.1
				_:
					room = _tick(_room_now(), STEP * rng.randi_range(1, 5))
			room = _tick(_room_now())
			var message := _violation(room)
			if not message.is_empty():
				violations += 1
				if first.is_empty():
					first = "run %d op %d: %s" % [run, op, message]
	_check(violations == 0, "fuzz invariants hold after every operation (%d violations, first: %s)" % [violations, first])


func _violation(room: Dictionary) -> String:
	var who := BOMB_CARRY.carrier(room)
	var dropped := BOMB_CARRY.is_dropped(room)
	if who != 0 and dropped:
		return "carried and dropped at once"
	var drop_position: Vector3 = room.get("bomb_drop_position", Vector3.ZERO)
	if not drop_position.is_finite():
		return "non-finite drop position"
	if bool(room.get("bomb_planted", false)) and (who != 0 or dropped):
		return "planted core still carried or dropped"
	if who != 0:
		var players := _players()
		if not players.has(who):
			return "carrier %d is not a player" % who
		if str(players[who].team_id) != "red" or bool(players[who].is_dead):
			return "carrier %d is not a living attacker" % who
		if not (room.members as Dictionary).values().has(who):
			return "carrier %d is not a room member" % who
	var public: Dictionary = BOMB_CARRY.public_state(room)
	if public.keys().size() != 3 or not (public.position as Vector3).is_finite():
		return "public state malformed"
	return ""
