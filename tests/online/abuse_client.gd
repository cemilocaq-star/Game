extends SceneTree
## Misbehaving and unlucky clients against a real server (tests/online/abuse_server.gd), real UDP.
## Roles (`-- --role=...`):
##   guards   idle connection is dropped; a player who leaves during a slow sign-in leaves no ghost
##            behind; a repeated sign-in is refused without ending the real session; endless bad
##            tickets get the peer dropped; room spam is rate limited.
##   fillN    opens a room and holds it (N = 1, 2 ...). The first N up to the cap succeed.
##   over     a player past the room cap: create and quick match are refused, nothing is opened.
##   rtarget / reporter  the player report: a reporter in a room with a target. Self reports, unknown
##            players, bad reasons and duplicates are refused; one valid report is accepted.
##   solo     the only player of a room may open a new one even when the server is at its cap.

const NET := preload("res://tests/online/network_under_test.gd")
const STUB := preload("res://tests/online/stub_player.gd")

var role := ""
var net
var stub
var _checks := 0
var _failures: Array[String] = []
var _messages: Array[String] = []
var _codes: Array[String] = []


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
	_close()
	if _failures.is_empty():
		print("ONLINE_RESULT %s PASS checks=%d" % [role, _checks])
		quit(0)
	else:
		print("ONLINE_RESULT %s FAIL failures=%d" % [role, _failures.size()])
		quit(1)


func _close() -> void:
	if get_multiplayer().multiplayer_peer != null:
		get_multiplayer().multiplayer_peer.close()
		get_multiplayer().multiplayer_peer = null
	if net != null:
		net.queue_free()
		net = null
	if stub != null:
		stub.queue_free()
		stub = null


## A real client node with a ticket for `who`; returns once connecting has started.
func _client(who: String, ticket: String = "") -> void:
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "sprint", "slide", "dash"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	_messages.clear()
	_codes.clear()
	net = NET.new()
	net.name = "OxenWarNetwork"
	root.add_child(net)
	stub = STUB.new()
	root.add_child(stub)
	net.set_local_player(stub, "Abuse " + who, Color.CYAN)
	net.connection_status_changed.connect(func(message: String): _messages.append(message))
	net.room_state_changed.connect(func(state: Dictionary):
		var code := str(state.get("code", ""))
		if not code.is_empty() and not _codes.has(code):
			_codes.append(code))
	net._last_host = "127.0.0.1"
	net._game_ticket = ticket if not ticket.is_empty() else "TESTTICKET-%s-%s" % [who, "x".repeat(40)]
	net._connect_now()


func _connected() -> bool:
	return get_multiplayer().multiplayer_peer != null and get_multiplayer().multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _count_messages(fragment: String) -> int:
	var total := 0
	for message in _messages:
		if message.contains(fragment):
			total += 1
	return total


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			role = argument.trim_prefix("--role=")
	root.get_tree().create_timer(60.0).timeout.connect(func():
		_check(false, "finished inside 60 s")
		_finish())
	match role:
		"guards":
			await _scenario_guards()
		"over":
			await _scenario_over()
		"solo":
			await _scenario_solo()
		"rtarget":
			await _scenario_report_target()
		"reporter":
			await _scenario_reporter()
		_:
			if role.begins_with("fill"):
				await _scenario_fill()
			else:
				_check(false, "unknown role " + role)
	_finish()


func _scenario_guards() -> void:
	# 1. An idle connection is dropped after the sign-in timeout (3 s here).
	var idle := ENetMultiplayerPeer.new()
	_check(idle.create_client("127.0.0.1", 2456) == OK, "idle client starts")
	get_multiplayer().multiplayer_peer = idle
	_check(await _wait_until(func(): return _connected(), 4.0), "idle client connects")
	var started := Time.get_ticks_msec()
	var dropped: bool = await _wait_until(func(): return idle.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED, 9.0)
	_check(dropped, "an idle connection is dropped by the server")
	_check(Time.get_ticks_msec() - started >= 2500, "...not before the timeout (%d ms)" % (Time.get_ticks_msec() - started))
	get_multiplayer().multiplayer_peer = null

	# 2. Leaving during a slow sign-in must not leave a ghost that blocks the same account.
	_client("slowghost")
	_check(await _wait_until(func(): return _connected(), 4.0), "slow-ticket client connects")
	await _wait(0.4)
	_close()
	await _wait(3.5)
	_client("slowghost")
	_check(await _wait_until(func(): return net.is_authenticated, 8.0), "the account can sign in again after leaving mid-check (no ghost)")
	_check(_count_messages("already connected") == 0, "no 'already connected' answer")

	# 3. A repeated sign-in is refused and does not end the working session.
	_close()
	await _wait(0.6)
	_client("twice")
	_check(await _wait_until(func(): return net.is_authenticated, 6.0), "normal sign-in works")
	net.rpc_id(1, "_server_authenticate", "TESTTICKET-other-" + "y".repeat(40))
	await _wait(0.6)
	_check(net.is_authenticated, "a refused repeated sign-in leaves the session signed in")
	net.request_quick_match("ffa", 4)
	_check(await _wait_until(func(): return not _codes.is_empty(), 4.0), "the session still works afterwards (room joined)")

	# 4. Endless bad tickets get the connection dropped.
	_close()
	await _wait(0.6)
	_client("bad", "short")
	_check(await _wait_until(func(): return _connected(), 4.0), "bad-ticket client connects")
	for i in range(9):
		await _wait(0.08)
		if _connected():
			net.rpc_id(1, "_server_authenticate", "bad%d" % i)
	var cut: bool = await _wait_until(func(): return not _connected(), 4.0)
	_check(cut, "a peer that keeps sending bad tickets is dropped")
	_check(not net.is_authenticated, "...and never became signed in")

	# 5. Room spam: ten create requests in a burst open one room; the rest are told to wait.
	_close()
	await _wait(0.6)
	_client("spammer")
	_check(await _wait_until(func(): return net.is_authenticated, 6.0), "spammer signs in")
	for i in range(10):
		net.request_create_room(true, "ffa", 4)
	await _wait(1.5)
	_check(_codes.size() == 1, "ten create requests in a burst opened one room (%d)" % _codes.size())
	_check(_count_messages("Too many requests") >= 5, "the rest were refused with a message (%d)" % _count_messages("Too many requests"))
	await _wait(0.5)
	net.request_create_room(true, "ffa", 4)
	_check(await _wait_until(func(): return _codes.size() == 2, 3.0), "after waiting a new request works again")
	await _wait(0.6)
	net.request_join_room("A".repeat(300))
	await _wait(0.8)
	_check(_count_messages("Room not found") >= 1, "an absurdly long room code is refused cleanly")


func _scenario_fill() -> void:
	_client(role)
	_check(await _wait_until(func(): return net.is_authenticated, 6.0), role + " signs in")
	net.request_create_room(true, "ffa", 4)
	_check(await _wait_until(func(): return not _codes.is_empty(), 4.0), role + " got a room (inside the cap)")
	print("ONLINE_NOTE %s: holding room %s" % [role, ",".join(_codes)])
	await _wait(14.0)


func _scenario_over() -> void:
	_client("over")
	_check(await _wait_until(func(): return net.is_authenticated, 6.0), "the extra player signs in")
	net.request_create_room(true, "ffa", 4)
	await _wait(1.2)
	_check(_codes.is_empty(), "no room was opened past the cap")
	_check(_count_messages("Server is full") >= 1, "the player is told the server is full")
	net.request_quick_match("ffa", 4)
	await _wait(1.2)
	_check(_codes.is_empty(), "quick match past the cap opens nothing")
	_check(_count_messages("Server is full") >= 2, "quick match is told the server is full")


func _scenario_solo() -> void:
	_client("solo")
	_check(await _wait_until(func(): return net.is_authenticated, 6.0), "solo signs in")
	net.request_create_room(true, "ffa", 4)
	_check(await _wait_until(func(): return _codes.size() == 1, 4.0), "solo got a room")
	await _wait(0.6)
	net.request_create_room(true, "ffa", 4)
	_check(await _wait_until(func(): return _codes.size() == 2, 4.0), "the only player of a room can open a new one at the cap")
	_check(_codes.size() == 2 and _codes[0] != _codes[1], "it is a different room")


func _scenario_report_target() -> void:
	_client("rtarget")
	_check(await _wait_until(func(): return net.is_authenticated, 6.0), "report target signs in")
	net.request_create_room(false, "ffa", 4) # a public room, so the reporter's quick match lands in it
	_check(await _wait_until(func(): return not _codes.is_empty(), 4.0), "report target opened a room")
	print("ONLINE_NOTE rtarget: holding room %s" % ",".join(_codes))
	await _wait(16.0)


func _scenario_reporter() -> void:
	var results: Array = []
	var others: Array[int] = []
	_client("reporter")
	net.report_result_received.connect(func(ok: bool, message: String): results.append([ok, message]))
	net.player_state_received.connect(func(peer: int, _state: Dictionary):
		if not others.has(peer):
			others.append(peer))
	_check(await _wait_until(func(): return net.is_authenticated, 6.0), "reporter signs in")
	# Reporting without a room is refused politely.
	net.request_report_player(12345, "cheating")
	_check(await _wait_until(func(): return results.size() == 1, 3.0), "a report outside a room gets an answer")
	_check(not results.is_empty() and not bool(results[0][0]), "...and it is refused")
	await _wait(0.6)
	net.request_quick_match("ffa", 4)
	_check(await _wait_until(func(): return not _codes.is_empty(), 5.0), "reporter joined a room")
	_check(await _wait_until(func(): return not others.is_empty(), 5.0), "reporter sees the other player")
	if others.is_empty():
		return
	var target: int = others[0]
	var me := get_multiplayer().get_unique_id()
	results.clear()
	net.request_report_player(me, "cheating")
	_check(await _wait_until(func(): return results.size() == 1, 3.0) and not bool(results[0][0]), "reporting yourself is refused")
	results.clear()
	net.rpc_id(1, "_server_report_player", target, "not_a_reason")
	_check(await _wait_until(func(): return results.size() == 1, 3.0) and not bool(results[0][0]), "an unknown reason is refused by the server")
	results.clear()
	net.request_report_player(99999, "cheating")
	_check(await _wait_until(func(): return results.size() == 1, 3.0) and not bool(results[0][0]), "a player who is not in the room is refused")
	results.clear()
	net.request_report_player(target, "cheating")
	_check(await _wait_until(func(): return results.size() == 1, 3.0), "a valid report gets an answer")
	_check(not results.is_empty() and bool(results[0][0]), "a valid report is accepted (%s)" % str(results))
	results.clear()
	net.request_report_player(target, "griefing")
	_check(await _wait_until(func(): return results.size() == 1, 3.0) and not bool(results[0][0]), "the same player cannot be reported twice in a match")
	_check(not results.is_empty() and "already" in str(results[0][1]).to_lower(), "...with the reason given (%s)" % str(results))
	# Client side: an invalid reason never leaves the client.
	results.clear()
	net.request_report_player(target, "bogus")
	await _wait(0.8)
	_check(results.is_empty(), "the client does not even send an unknown reason")
