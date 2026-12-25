extends SceneTree
## One client of the warm-up / countdown online test (tests/run_prematch_test.sh). `-- --role=A` and `B` are there
## before the match; `-- --role=C` joins while it runs. Real server process, real UDP sockets, the real network
## script. Checks over the wire: warm-up keeps the clock still and lets players walk, one "ready" is not enough,
## both clients see the same countdown and the same start (the times are printed for the script to compare),
## walking is held during the count and free after it, and a late joiner drops into the running match.

const NET := preload("res://tests/online/network_under_test.gd")
const STUB := preload("res://tests/online/stub_player.gd")
const ARENA := preload("res://scripts/arena_layout.gd")

var role := "A"
var net
var stub
var _code := ""
var _prematch: Dictionary = {}
var _members: Array = []
var _local: Dictionary = {}
var _round_left := -1.0
var _stage_at: Dictionary = {}
var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
		print("ONLINE_FAIL %s: %s" % [role, message])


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
	Input.action_release("move_back")
	if net != null and net.multiplayer.multiplayer_peer != null:
		net.multiplayer.multiplayer_peer.close()
	if _failures.is_empty():
		print("ONLINE_RESULT %s PASS checks=%d" % [role, _checks])
		quit(0)
	else:
		print("ONLINE_RESULT %s FAIL failures=%d" % [role, _failures.size()])
		quit(1)


func _stage() -> String:
	return str(_prematch.get("stage", ""))


func _me() -> Dictionary:
	for member in _members:
		if str(member.get("user_id", "")) == str(net.local_user_id):
			return member
	return {}


func _position() -> Vector3:
	return _local.get("position", Vector3.ZERO)


## Walks (towards +Z, open plaza) for `seconds` and returns how far the server moved this player.
func _walk(seconds: float) -> float:
	var before := _position()
	Input.action_press("move_back")
	await _wait(seconds)
	Input.action_release("move_back")
	await _wait(0.3)
	var moved := _position() - before
	moved.y = 0.0
	return moved.length()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "slide", "dash", "sprint"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	create_timer(80.0).timeout.connect(func():
		_check(false, "the whole test finished inside 80 seconds")
		_finish())
	net = NET.new()
	net.name = "OxenWarNetwork"
	root.add_child(net)
	ARENA.build_collision(root, 0)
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
	stub.global_position = Vector3(0.0, 1.5, 14.0)
	net.set_local_player(stub, "Pre" + role, Color.CYAN)
	net.local_state_received.connect(func(state: Dictionary):
		_local = state
		net.reconcile_local_player(state))
	net.room_state_changed.connect(_on_room_state)
	process_frame.connect(_tick)

	net._last_host = OS.get_environment("OXENWAR_TEST_HOST") if not OS.get_environment("OXENWAR_TEST_HOST").is_empty() else "127.0.0.1"
	net._game_ticket = "TESTTICKET-%s-%s" % [role, "x".repeat(40)]
	net._connect_now()
	_check(await _wait_until(func(): return net.is_authenticated, 10.0), "authenticated")
	if not net.is_authenticated:
		_finish()
		return
	net.request_quick_match("ffa", 0)
	_check(await _wait_until(func(): return not _code.is_empty() and not _prematch.is_empty(), 6.0), "joined a room and got its pre-match state")
	_check(await _wait_until(func(): return not _local.is_empty(), 6.0), "received snapshots")
	_check(bool(_me().get("loading", false)), "the server counts me as loading until I say otherwise")
	net.request_match_loaded()
	_check(await _wait_until(func(): return not bool(_me().get("loading", true)), 4.0), "loaded is acknowledged")
	if role == "C":
		await _run_late()
	else:
		await _run_early()
	_finish()


func _run_early() -> void:
	_check(_stage() == "warmup", "a new room is in warm-up (%s)" % _stage())
	_check(await _wait_until(func(): return int(_prematch.get("loaded", 0)) == 2, 10.0), "both players loaded")
	if role == "B":
		await _wait(0.4)
	var walked: float = await _walk(0.6)
	_check(walked > 1.0, "walking works in warm-up (%.2f m)" % walked)
	_check(is_equal_approx(_round_left, 300.0), "the round clock stands still in warm-up (%.1f)" % _round_left)
	if role == "A":
		net.request_match_ready(true)
		_check(await _wait_until(func(): return bool(_me().get("ready", false)), 3.0), "my READY is shown")
	else:
		_check(await _wait_until(func(): return int(_prematch.get("ready", 0)) == 1, 6.0), "the other player's READY arrives")
		await _wait(0.8)
		_check(_stage() == "warmup", "one READY of two does not start the match")
		net.request_match_ready(true)
	_check(await _wait_until(func(): return _stage() == "countdown", 8.0), "the countdown starts when both are ready")
	await _wait(0.6) # placed on the spawn
	var held: float = await _walk(1.0)
	_check(held < 0.2, "walking is held during the count (%.2f m)" % held)
	_check(await _wait_until(func(): return _stage() == "live", 8.0), "the match starts")
	await _wait(0.4)
	var free: float = await _walk(0.6)
	_check(free > 1.0, "walking works again after GO (%.2f m)" % free)
	_check(_round_left < 299.0, "the round clock runs in the match (%.1f)" % _round_left)
	_check(int(_local.get("score", -1)) == 0, "the match starts from zero")
	print("ONLINE_TIME %s countdown=%.3f live=%.3f" % [role, float(_stage_at.get("countdown", 0.0)), float(_stage_at.get("live", 0.0))])
	# Stay while the late joiner looks around.
	_check(await _wait_until(func(): return _members.size() == 3, 25.0), "the late joiner appears in the room")
	await _wait(2.0)


func _run_late() -> void:
	_check(_stage() == "live", "a late joiner is told the match is running (%s)" % _stage())
	_check(_members.size() == 3, "all three are in the same room (%d)" % _members.size())
	_check(await _wait_until(func(): return not _local.is_empty() and not bool(_local.get("dead", true)), 4.0), "and spawns at once")
	_check(_round_left < 300.0, "with the running clock (%.1f)" % _round_left)
	net.request_match_ready(true)
	await _wait(0.6)
	_check(_stage() == "live" and not bool(_me().get("ready", false)), "READY does nothing in a running match")


func _tick() -> void:
	if stub == null:
		return
	stub.movement_locked = _stage() == "countdown"
	stub.input_vector = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	stub.look_yaw = 0.0
	stub.rotation.y = 0.0


func _on_room_state(state: Dictionary) -> void:
	if not str(state.get("code", "")).is_empty() and state.has("members"):
		_code = str(state.code)
		_members = state.members
	if state.has("prematch"):
		_prematch = state["prematch"]
		if not _stage_at.has(_stage()):
			_stage_at[_stage()] = Time.get_unix_time_from_system()
	if state.has("round_left"):
		_round_left = float(state.round_left)
