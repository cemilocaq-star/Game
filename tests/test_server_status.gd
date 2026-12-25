extends SceneTree
## GET /status data: counts only, never room codes, user ids or names (the endpoint is public).

const NETWORK := preload("res://scripts/oxenwar_network.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var rooms := {
		"ABCDEF": {"phase": "playing", "mode": "bomb", "members": {"u1": {}, "u2": {}, "u3": {}}},
		"GHJKLM": {"phase": "voting", "mode": "ffa", "members": {"u4": {}}},
		"NPQRST": {"phase": "playing", "mode": "bomb", "members": {}},
	}
	var status: Dictionary = NETWORK.build_status(4, 32, rooms, 120, true)
	if status.status != "ok" or status.service != "oxenwar":
		failures.append("status says ok")
	if int(status.protocol) != NETWORK.PROTOCOL_VERSION or NETWORK.PROTOCOL_VERSION < 1:
		failures.append("protocol version is reported")
	if int(status.players) != 4 or int(status.max_players) != 32 or int(status.free_slots) != 28:
		failures.append("player counts: %s" % str(status))
	if int(status.rooms) != 3 or int(status.players_in_rooms) != 4:
		failures.append("room counts: %s" % str(status))
	if int(status.rooms_by_phase.playing) != 2 or int(status.rooms_by_phase.voting) != 1 or int(status.rooms_by_mode.bomb) != 2:
		failures.append("grouping by phase and mode: %s" % str(status))
	var text := JSON.stringify(status)
	for secret in ["ABCDEF", "GHJKLM", "NPQRST", "u1", "u4"]:
		if text.contains(secret):
			failures.append("the public status leaks %s" % secret)
	if int(NETWORK.build_status(40, 32, {}, 0, false).free_slots) != 0:
		failures.append("free slots never go negative")
	if NETWORK.build_status(0, 32, {}, 0, true, true).status != "draining":
		failures.append("a draining server says so")
	if NETWORK.build_status(0, 32, {}, 0, true).status != "ok":
		failures.append("a normal server says ok")
	if failures.is_empty():
		print("PASS: server status (counts, protocol, no room codes or ids)")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
