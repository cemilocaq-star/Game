extends SceneTree
## One client of the competitive online test. `-- --role=A` is the first to join (red, the shooter), `-- --role=B`
## the second (blue, the target). Real server process, real UDP sockets, the real network script. Checks over
## the wire: warm-up -> freeze time, the freeze lock on walking and shooting, buying (accepted and refused),
## the live round, a kill, kill money, the round result and its money, and the next round (survivors keep
## their weapon, the fallen get the pistol). Prints ONLINE_RESULT <role> PASS|FAIL.

const NET := preload("res://tests/online/network_under_test.gd")
const STUB := preload("res://tests/online/stub_player.gd")
const ARENA := preload("res://scripts/arena_layout.gd")
const CATALOG := preload("res://scripts/weapon_catalog.gd")
const COMP := preload("res://scripts/competitive_match.gd")
const MAP := 4

var role := "A"
var net
var stub
var _yaw := 0.0
var _stub_placed := false
var _room_code := ""
var _match: Dictionary = {}
var _phases_seen: Array[String] = []
var _local: Dictionary = {}
var _carry: Dictionary = {}
var _carry_ever_mine_while_blue := false
var _my_peer := 0
var _others: Dictionary = {}
var _other_peer := -1
var _fx: Array = []
var _kill_feed: Array = []
var _messages: Array[String] = []
var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
		print("ONLINE_FAIL %s: %s" % [role, message])


func _note(message: String) -> void:
	print("ONLINE_NOTE %s: %s" % [role, message])


func _wait_until(condition: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await process_frame
	return bool(condition.call())


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _finish() -> void:
	if net != null and net.multiplayer.multiplayer_peer != null:
		net.multiplayer.multiplayer_peer.close()
	if _failures.is_empty():
		print("ONLINE_RESULT %s PASS checks=%d" % [role, _checks])
		quit(0)
	else:
		print("ONLINE_RESULT %s FAIL failures=%d" % [role, _failures.size()])
		quit(1)


func _phase() -> String:
	return str(_match.get("phase", ""))


func _money() -> int:
	return int(_local.get("money", -1))


func _owned() -> Array[String]:
	return CATALOG.owned_from_mask(int(_local.get("owned_mask", 0)))


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "slide", "dash", "sprint"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	get_root().get_tree().create_timer(110.0).timeout.connect(func():
		_check(false, "the whole test finished inside 110 seconds")
		_finish())
	net = NET.new()
	net.name = "OxenWarNetwork"
	root.add_child(net)
	ARENA.build_collision(root, MAP)
	stub = STUB.new()
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	collider.shape = capsule
	collider.position.y = 0.9
	stub.add_child(collider)
	stub.collision_layer = 2
	stub.collision_mask = 1
	root.add_child(stub)
	stub.global_position = Vector3(0.0, 1.5, 6.0)
	net.set_local_player(stub, "Comp" + role, Color.CYAN)
	net.local_state_received.connect(_on_local_state)
	net.player_state_received.connect(_on_other_state)
	net.room_state_changed.connect(_on_room_state)
	net.blaster_fx_received.connect(func(shooter: int, _o: Vector3, _e: Vector3, _w: String): _fx.append(shooter))
	net.kill_feed_received.connect(func(killer: String, victim: String, weapon: String): _kill_feed.append([killer, victim, weapon]))
	net.connection_status_changed.connect(func(message: String): _messages.append(message))
	process_frame.connect(_tick)

	net._last_host = OS.get_environment("OXENWAR_TEST_HOST") if not OS.get_environment("OXENWAR_TEST_HOST").is_empty() else "127.0.0.1"
	net._game_ticket = "TESTTICKET-%s-%s" % [role, "x".repeat(40)]
	net._connect_now()
	_check(await _wait_until(func(): return net.is_authenticated, 10.0), "authenticated against the server with a ticket")
	if not net.is_authenticated:
		_finish()
		return
	net.request_quick_match("competitive", MAP)
	_check(await _wait_until(func(): return not _room_code.is_empty(), 6.0), "joined a competitive room")
	_check(await _wait_until(func(): return not _local.is_empty(), 6.0), "received authoritative snapshots")
	_check(await _wait_until(func(): return _other_peer != -1, 25.0), "the other player appeared in my snapshots")
	if _other_peer == -1 or _local.is_empty():
		_finish()
		return
	_check(await _wait_until(func(): return _phase() == COMP.PHASE_FREEZE, 6.0), "the match left warm-up for freeze time once both teams were in (phase %s)" % _phase())
	_note("room %s team %s spawn %s" % [_room_code, str(_local.get("team_id")), str(_local.get("position"))])
	if role == "A":
		await _run_red()
	else:
		await _run_blue()
	_finish()


func _tick() -> void:
	if stub == null:
		return
	stub.input_vector = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	stub.look_yaw = _yaw
	stub.rotation.y = _yaw


func _on_room_state(state: Dictionary) -> void:
	if not str(state.get("code", "")).is_empty():
		_room_code = str(state.code)
	if state.has("bomb_carry"):
		_carry = state["bomb_carry"]
		if role == "B" and int(_carry.get("carrier", 0)) == net.multiplayer.get_unique_id():
			_carry_ever_mine_while_blue = true
	if state.has("match"):
		_match = state["match"]
		if _phases_seen.is_empty() or _phases_seen[-1] != _phase():
			_phases_seen.append(_phase())


func _on_local_state(state: Dictionary) -> void:
	_local = state
	if not _stub_placed and state.get("position") is Vector3:
		stub.global_position = state.position
		stub.velocity = Vector3.ZERO
		_stub_placed = true
	net.reconcile_local_player(state)


func _on_other_state(peer: int, state: Dictionary) -> void:
	_others[peer] = state
	_other_peer = peer


func _yaw_toward(from: Vector3, to: Vector3) -> float:
	var flat := to - from
	return atan2(-flat.x, -flat.z)


func _other_position() -> Vector3:
	return (_others[_other_peer].get("position", Vector3.ZERO)) as Vector3


## Distance on the ground plane only (the test spawn drops players 1.5 m onto the floor).
func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _face_other() -> Vector3:
	var mine: Vector3 = _local.position
	_yaw = _yaw_toward(mine, _other_position())
	await _wait(0.25)
	mine = _local.position
	return ((_other_position() + Vector3.UP * 0.9) - (mine + Vector3.UP * 1.45)).normalized()


## What both roles check about the start of round 1: the economy and the freeze lock.
func _check_freeze_start() -> void:
	_check(int(_match.get("round_no", 0)) == 1 and bool(_match.get("pistol_round", false)), "round 1 is announced as a pistol round: %s" % str(_match))
	_check(_money() == COMP.START_MONEY, "I start with %d money (got %d)" % [COMP.START_MONEY, _money()])
	_check(_owned() == ["pistol"] and str(_local.get("equipped_weapon_id", "")) == "pistol", "I own and hold only the free pistol: %s" % str(_owned()))
	_check(float(_local.get("spawn_protect_left", 1.0)) == 0.0, "no spawn protection in a competitive round")


func _run_red() -> void:
	_check_freeze_start()
	_check(str(_local.get("team_id", "")) == "red", "the first player to join is red")
	# --- Freeze time: walking does nothing, shooting does nothing.
	var start: Vector3 = _local.position
	Input.action_press("move_left")
	await _wait(1.0)
	Input.action_release("move_left")
	await _wait(0.4)
	await _wait(0.6) # let the drop onto the floor settle
	var drift := _flat_distance(_local.position, start)
	_check(_phase() == COMP.PHASE_FREEZE, "still in freeze time after a second")
	_check(drift < 0.3, "walking during freeze time moved me only %.2f m on the ground (server-enforced lock)" % drift)
	var aim := await _face_other()
	var fx_before := _fx.size()
	net.request_blaster_fire("pistol", aim, false)
	await _wait(0.5)
	_check(_fx.size() == fx_before, "a shot during freeze time is refused")
	# --- Buying: too expensive is refused with the reason, an affordable one is paid and equipped.
	var messages_before := _messages.size()
	net.request_buy_weapon("sniper")
	await _wait(0.5)
	_check(_money() == COMP.START_MONEY and not _owned().has("sniper"), "the sniper (4750) cannot be bought with 800")
	_check(_messages.size() > messages_before and "Not enough money" in _messages[-1], "the server says why: %s" % (_messages[-1] if not _messages.is_empty() else "nothing"))
	net.request_buy_weapon("revolver")
	_check(await _wait_until(func(): return _owned().has("revolver"), 3.0), "the revolver (600) was bought")
	_check(_money() == COMP.START_MONEY - CATALOG.price("revolver"), "and paid for: %d left" % _money())
	_check(await _wait_until(func(): return str(_local.get("equipped_weapon_id", "")) == "revolver", 2.0), "and equipped by the server")
	# Selecting something that is not owned is ignored.
	net.request_select_weapon("assault_rifle")
	await _wait(0.5)
	_check(str(_local.get("equipped_weapon_id", "")) == "revolver", "an unowned weapon cannot be equipped")
	# --- Live round.
	_check(await _wait_until(func(): return _phase() == COMP.PHASE_LIVE, COMP.FREEZE_SECONDS + 3.0), "freeze time ended in a live round")
	_check(await _wait_until(func(): return not (_others[_other_peer].get("dead", false) as bool), 1.0), "the other player is alive")
	net.request_buy_weapon("smg")
	await _wait(0.5)
	_check(not _owned().has("smg"), "buying is closed in a live round")
	await _check_carry_red()
	aim = await _face_other()
	fx_before = _fx.size()
	net.request_blaster_fire("revolver", aim, false)
	await _wait(0.6)
	_check(_fx.size() > fx_before, "a shot in the live round is accepted")
	var shots := 1
	while shots < 14 and not (_others[_other_peer].get("dead", false) as bool):
		aim = await _face_other()
		net.request_blaster_fire("revolver", aim, false)
		shots += 1
		await _wait(0.5)
	_check(bool(_others[_other_peer].get("dead", false)), "the blue player was killed with the revolver (%d shots)" % shots)
	# --- Round result and money.
	_check(await _wait_until(func(): return _phase() == COMP.PHASE_ROUND_END, 3.0), "the round ended when the last defender fell")
	_check(int(_match.get("score_red", 0)) == 1 and int(_match.get("score_blue", 0)) == 0, "the score is red 1 - blue 0: %s" % str(_match))
	_check(str(_match.get("last_round_winner", "")) == "red", "red won the round")
	var expected := COMP.START_MONEY - CATALOG.price("revolver") + COMP.kill_reward("revolver") + COMP.WIN_REWARD
	_check(await _wait_until(func(): return _money() == expected, 2.0), "kill money + win reward: expected %d, got %d" % [expected, _money()])
	fx_before = _fx.size()
	net.request_blaster_fire("revolver", aim, false)
	await _wait(0.5)
	_check(_fx.size() == fx_before, "no shooting between rounds")
	# --- Round 2: everybody alive, I (a survivor) keep the revolver.
	_check(await _wait_until(func(): return _phase() == COMP.PHASE_FREEZE and int(_match.get("round_no", 0)) == 2, COMP.ROUND_END_SECONDS + 3.0), "round 2 began in freeze time")
	_check(await _wait_until(func(): return not (_others[_other_peer].get("dead", true) as bool), 2.0), "the fallen player is back for round 2")
	_check(_owned().has("revolver") and str(_local.get("equipped_weapon_id", "")) == "revolver", "as a survivor I keep my revolver")
	_check(_money() == expected, "and my money (%d)" % _money())
	_check(_phases_seen.has(COMP.PHASE_LIVE) and _phases_seen.has(COMP.PHASE_ROUND_END), "I was told about every phase: %s" % str(_phases_seen))
	_note("phases %s money %d shots %d" % [str(_phases_seen), _money(), shots])


## IP-3 over the wire: the only attacker carries the core, malformed requests change nothing, the carrier drops it
## and picks it up again, and the snapshot tells everybody where it is.
func _check_carry_red() -> void:
	var me: int = net.multiplayer.get_unique_id()
	_check(await _wait_until(func(): return int(_carry.get("carrier", 0)) == me, 3.0), "the only attacker carries the Energy Core in the live round: %s" % str(_carry))
	_check(not bool(_carry.get("dropped", true)), "and it is not on the ground")
	# Malformed requests: wrong argument counts and types must not crash the server or change the state.
	net.rpc_id(1, "_server_objective_drop", 123, "junk", Vector3(NAN, 0, 0))
	net.rpc_id(1, "_server_objective_interact", {"x": 1})
	net.rpc_id(1, "_server_objective_drop", null)
	await _wait(0.6)
	_check(int(_carry.get("carrier", 0)) == me and not bool(_carry.get("dropped", true)), "malformed carry requests changed nothing: %s" % str(_carry))
	var here: Vector3 = _local.position
	net.request_objective_drop()
	_check(await _wait_until(func(): return bool(_carry.get("dropped", false)), 3.0), "the carrier's drop request puts the core on the ground")
	_check(int(_carry.get("carrier", -1)) == 0, "nobody carries it then")
	_check(_flat_distance(_carry.get("position", Vector3.ZERO), here) < 1.5, "it lies where the carrier stood: %s vs %s" % [str(_carry.get("position")), str(here)])
	net.request_objective_drop()
	await _wait(0.4)
	_check(bool(_carry.get("dropped", false)), "dropping twice does nothing")
	net.request_objective_interact()
	_check(await _wait_until(func(): return int(_carry.get("carrier", 0)) == me and not bool(_carry.get("dropped", true)), 3.0), "the same key picks it up again within range")


func _run_blue() -> void:
	_check_freeze_start()
	_check(str(_local.get("team_id", "")) == "blue", "the second player is blue")
	var start: Vector3 = _local.position
	Input.action_press("move_right")
	await _wait(1.0)
	Input.action_release("move_right")
	await _wait(0.4)
	_check(_flat_distance(_local.position, start) < 0.3, "I cannot walk during freeze time either")
	# Stand still through the live round; the red player shoots me.
	_check(await _wait_until(func(): return _phase() == COMP.PHASE_LIVE, COMP.FREEZE_SECONDS + 3.0), "freeze time ended in a live round")
	# A defender asks for everything the carrier can do: nothing may come of it.
	for _i in range(6):
		net.request_objective_drop()
		net.request_objective_interact()
		await _wait(0.2)
	_check(not _carry_ever_mine_while_blue, "a defender never ends up carrying the core")
	var walked_from: Vector3 = _local.position
	Input.action_press("move_right")
	# The authoritative position comes back over the network. A fixed 0.4 s window broke under 140 ms of delay and
	# bursty loss (tests/run_netcond_test.sh), so wait for the movement instead; what is checked is that walking
	# works again after freeze time, not how fast the answer arrives.
	var pressed_at := Time.get_ticks_msec()
	var walked := await _wait_until(func(): return _flat_distance(_local.position, walked_from) > 0.5, 3.0)
	Input.action_release("move_right")
	print("ONLINE_NOTE B: first visible movement after %d ms" % (Time.get_ticks_msec() - pressed_at))
	_check(walked, "in the live round walking works again")
	_check(await _wait_until(func(): return bool(_local.get("dead", false)), 25.0), "I was killed in the live round")
	_check(await _wait_until(func(): return _phase() == COMP.PHASE_ROUND_END, 3.0), "the round ended")
	_check(not _carry_ever_mine_while_blue, "still: no carry for a defender at any point")
	_check(not _kill_feed.is_empty() and str(_kill_feed[0][1]) == "TestB", "the kill feed names me as the victim")
	var expected := COMP.START_MONEY + COMP.loss_reward(1)
	_check(await _wait_until(func(): return _money() == expected, 2.0), "loss bonus: expected %d, got %d" % [expected, _money()])
	_check(bool(_local.get("dead", false)), "I stay dead until the next round (no respawn mid-match)")
	_check(await _wait_until(func(): return _phase() == COMP.PHASE_FREEZE and int(_match.get("round_no", 0)) == 2, COMP.ROUND_END_SECONDS + 3.0), "round 2 began in freeze time")
	_check(await _wait_until(func(): return not bool(_local.get("dead", true)), 2.0), "I am alive again for round 2")
	_check(_owned() == ["pistol"] and str(_local.get("equipped_weapon_id", "")) == "pistol", "the fallen start the next round with the pistol only: %s" % str(_owned()))
	_check(_money() == expected, "money carried over (%d)" % _money())
	_check(int(_match.get("score_red", 0)) == 1, "the score I see: %s" % str(_match))
	_note("phases %s money %d" % [str(_phases_seen), _money()])
