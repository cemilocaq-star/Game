extends SceneTree
## Planned shutdown (a redeploy). One client plays in a room; the test then writes the drain request file the hosting
## entrypoint writes on SIGTERM. The real server must: warn the player (twice, with the seconds left), refuse a new
## room with a reason, publish status "draining", and quit by itself (tests/run_drain_test.sh checks exit code 0).
## Prints ONLINE_RESULT drain PASS|FAIL.

const NET := preload("res://tests/online/network_under_test.gd")
const STUB := preload("res://tests/online/stub_player.gd")
const ARENA := preload("res://scripts/arena_layout.gd")
const MAP := 4
const DRAIN_SECONDS := 4

var net
var stub
var _messages: Array[String] = []
var _room_code := ""
var _local: Dictionary = {}
var _server_gone := false
var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
		print("ONLINE_FAIL drain: %s" % message)


func _note(message: String) -> void:
	print("ONLINE_NOTE drain: %s" % message)


func _wait_until(condition: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await process_frame
	return bool(condition.call())


func _count_messages(prefix: String) -> int:
	var count := 0
	for message in _messages:
		if message.begins_with(prefix):
			count += 1
	return count


func _finish() -> void:
	if net != null and net.multiplayer.multiplayer_peer != null:
		net.multiplayer.multiplayer_peer.close()
	if _failures.is_empty():
		print("ONLINE_RESULT drain PASS checks=%d" % _checks)
		quit(0)
	else:
		print("ONLINE_RESULT drain FAIL failures=%d" % _failures.size())
		quit(1)


func _run() -> void:
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "slide", "dash", "sprint"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	get_root().get_tree().create_timer(60.0).timeout.connect(func():
		_check(false, "the whole test finished inside 60 seconds")
		_finish())
	var drain_path := OS.get_environment("OXENWAR_DRAIN_FILE")
	var status_path := OS.get_environment("OXENWAR_STATUS_FILE")
	if drain_path.is_empty() or status_path.is_empty():
		_check(false, "OXENWAR_DRAIN_FILE and OXENWAR_STATUS_FILE are set")
		_finish()
		return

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
	net.set_local_player(stub, "TestDrain", Color.CYAN)
	net.local_state_received.connect(func(state: Dictionary): _local = state)
	net.room_state_changed.connect(func(state: Dictionary):
		if not str(state.get("code", "")).is_empty():
			_room_code = str(state.code))
	net.connection_status_changed.connect(func(message: String): _messages.append(message))
	net.multiplayer.server_disconnected.connect(func(): _server_gone = true)

	net._last_host = OS.get_environment("OXENWAR_TEST_HOST") if not OS.get_environment("OXENWAR_TEST_HOST").is_empty() else "127.0.0.1"
	net._game_ticket = "TESTTICKET-drain-%s" % "x".repeat(40)
	net._connect_now()

	_check(await _wait_until(func(): return net.is_authenticated, 10.0), "authenticated against the server with a ticket")
	if not net.is_authenticated:
		_finish()
		return
	net.request_quick_match("ffa", MAP)
	_check(await _wait_until(func(): return not _room_code.is_empty(), 6.0), "joined a room")
	_check(await _wait_until(func(): return not _local.is_empty(), 6.0), "received authoritative snapshots")
	_check(_count_messages("Room: Server is restarting") == 0, "no restart warning before the request")

	# What server/render_entrypoint.py does when Render sends SIGTERM.
	var request := FileAccess.open(drain_path, FileAccess.WRITE)
	if request == null:
		_check(false, "the test could write the drain request file")
		_finish()
		return
	request.store_string(str(DRAIN_SECONDS))
	request.close()
	var requested_at := Time.get_ticks_msec()

	_check(await _wait_until(func(): return _count_messages("Room: Server is restarting in") >= 1, 3.0), "the player is warned that the server is restarting")
	_note("first warning after %d ms" % (Time.get_ticks_msec() - requested_at))
	# New rooms and joins are refused with a reason while the server drains. (The server rate-limits room
	# requests to one per 400 ms, so wait that out first or the answer would be "Too many requests".)
	await create_timer(0.6).timeout
	net.request_quick_match("ffa", MAP)
	_check(await _wait_until(func(): return _messages.has("Room: Server is restarting, try again in a minute"), 3.0), "a new match is refused with a reason while draining")
	# The public status says so (the file is what GET /status serves).
	var draining_status := false
	for _i in range(20):
		var text := FileAccess.get_file_as_string(status_path)
		var json := JSON.new()
		if json.parse(text) == OK and typeof(json.data) == TYPE_DICTIONARY and str((json.data as Dictionary).get("status", "")) == "draining":
			draining_status = true
			break
		await create_timer(0.1).timeout
	_check(draining_status, "the status file says draining")
	# A final warning arrives when 3 seconds are left.
	_check(await _wait_until(func(): return _count_messages("Room: Server is restarting in") >= 2, 4.0), "a final warning arrives shortly before the server quits")
	# And the server really goes away (the player's connection closes).
	_check(await _wait_until(func(): return _server_gone, 15.0), "the player's connection closes when the server quits")
	_note("connection closed %d ms after the request" % (Time.get_ticks_msec() - requested_at))
	_finish()
