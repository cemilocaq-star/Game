extends SceneTree
## Stamina over the wire: one dedicated server (real UDP, the real network script) and one client that holds
## forward + sprint. The server's snapshots must show the drain, the exhausted lock, the locked sprint (the key
## stays held, the bar refills instead of draining) and the return of the sprint after the recovery level; the
## client's predicted body (same movement code as the server) must agree with the snapshots the way main.gd
## applies them. Prints ONLINE_RESULT stamina PASS|FAIL.

const NET := preload("res://tests/online/network_under_test.gd")
const STUB := preload("res://tests/online/stub_player.gd")
const ARENA := preload("res://scripts/arena_layout.gd")
const MAP := 4

var net
var stub
var _room_code := ""
var _local: Dictionary = {}
var _trace: Array = [] ## [seconds, stamina, exhausted] from each snapshot
var _t0 := 0
var _checks := 0
var _failures: Array[String] = []
var _worst_gap := 0.0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
		print("ONLINE_FAIL stamina: %s" % message)


func _wait_until(condition: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await process_frame
	return bool(condition.call())


func _finish() -> void:
	Input.action_release("move_forward")
	Input.action_release("sprint")
	if net != null and net.multiplayer.multiplayer_peer != null:
		net.multiplayer.multiplayer_peer.close()
	if _failures.is_empty():
		print("ONLINE_RESULT stamina PASS checks=%d" % _checks)
		quit(0)
	else:
		print("ONLINE_RESULT stamina FAIL failures=%d" % _failures.size())
		quit(1)


func _run() -> void:
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "slide", "dash", "sprint"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	get_root().get_tree().create_timer(80.0).timeout.connect(func():
		_check(false, "the whole test finished inside 80 seconds")
		_finish())
	net = NET.new()
	net.name = "OxenWarNetwork"
	root.add_child(net)
	ARENA.build_collision(root, MAP)
	stub = STUB.new()
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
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
	net.set_local_player(stub, "Stamina", Color.CYAN)
	net.local_state_received.connect(_on_local_state)
	net.room_state_changed.connect(func(state: Dictionary):
		if not str(state.get("code", "")).is_empty():
			_room_code = str(state.code))
	process_frame.connect(_tick)
	net._last_host = OS.get_environment("OXENWAR_TEST_HOST") if not OS.get_environment("OXENWAR_TEST_HOST").is_empty() else "127.0.0.1"
	net._game_ticket = "TESTTICKET-stamina-%s" % "x".repeat(40)
	net._connect_now()
	_check(await _wait_until(func(): return net.is_authenticated, 10.0), "authenticated against the server with a ticket")
	if not net.is_authenticated:
		_finish()
		return
	net.request_quick_match("ffa", MAP)
	_check(await _wait_until(func(): return not _room_code.is_empty(), 6.0), "joined a room")
	_check(await _wait_until(func(): return not _local.is_empty(), 6.0), "received authoritative snapshots")
	# Spawn protection and the first snapshots settle, then the bar must be full and unlocked.
	await create_timer(1.0).timeout
	_check(float(_local.get("stamina", 0.0)) >= 99.0 and not bool(_local.get("exhausted", true)), "starts with a full, unlocked bar: %s" % str(_local.get("stamina")))
	_check(_local.has("exhausted"), "the snapshot carries the exhausted flag")

	_t0 = Time.get_ticks_msec()
	Input.action_press("move_forward")
	Input.action_press("sprint")
	# First sprint: the bar drains at about 15 per second until the server reports exhausted.
	_check(await _wait_until(func(): return bool(_local.get("exhausted", false)), 12.0), "the server reports exhausted after the bar is spent")
	var exhausted_at := (Time.get_ticks_msec() - _t0) / 1000.0
	_check(absf(exhausted_at - 100.0 / 15.0) < 1.0, "first sprint lasted 6.7 s +/- 1 (%.2f s)" % exhausted_at)
	# While locked, with the key still held: no drain, the bar refills; the client's body does not sprint.
	var lock_start := Time.get_ticks_msec()
	var lowest := 100.0
	var sprint_frames_in_lock := 0
	var predicted_in_lock := 0
	while bool(_local.get("exhausted", false)) and Time.get_ticks_msec() - lock_start < 9000:
		await process_frame
		lowest = minf(lowest, float(_local.get("stamina", 100.0)))
		if bool(_local.get("exhausted", false)) and bool(stub.sprint_active) and float(_local.get("stamina", 0.0)) < 38.0:
			sprint_frames_in_lock += 1
	var lock_seconds := (Time.get_ticks_msec() - lock_start) / 1000.0
	_check(not bool(_local.get("exhausted", true)), "the lock ended by itself")
	_check(absf(lock_seconds - 4.13) < 0.8, "the lock lasted about 4.1 s (%.2f s)" % lock_seconds)
	_check(lowest <= 1.0, "the bar really reached the bottom (%.1f)" % lowest)
	_check(sprint_frames_in_lock <= 8, "the client body never sprinted during the lock (%d frames)" % sprint_frames_in_lock)
	_check(float(_local.get("stamina", 0.0)) >= 39.0, "the lock ended at the recovery level (%.1f)" % float(_local.get("stamina", 0.0)))
	# After the recovery the sprint works again (the bar falls again).
	var after := float(_local.get("stamina", 0.0))
	await create_timer(1.0).timeout
	_check(float(_local.get("stamina", 100.0)) < after - 8.0, "sprinting works again after recovery (%.1f -> %.1f)" % [after, float(_local.get("stamina", 0.0))])
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await create_timer(1.5).timeout
	# Rested again: regeneration works without the key.
	var rested := float(_local.get("stamina", 0.0))
	await create_timer(1.5).timeout
	_check(float(_local.get("stamina", 0.0)) > rested + 15.0, "the bar refills when not sprinting (%.1f -> %.1f)" % [rested, float(_local.get("stamina", 0.0))])
	_check(_worst_gap < 6.0, "the client's predicted stamina stayed within 6 of the server's (worst %.2f)" % _worst_gap)
	_finish()


func _tick() -> void:
	if stub == null:
		return
	stub.input_vector = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	stub.sprinting = Input.is_action_pressed("sprint")
	if not _local.is_empty():
		_worst_gap = maxf(_worst_gap, absf(float(stub.stamina) - float(_local.get("stamina", stub.stamina))))


func _on_local_state(state: Dictionary) -> void:
	_local = state
	# The same call main.gd makes for the real player.
	stub.apply_server_stamina(float(state.get("stamina", stub.stamina)), bool(state.get("exhausted", false)))
	net.reconcile_local_player(state)
