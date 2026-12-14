extends "res://scripts/oxenwar_network.gd"
## The real OxenWar network script with the two things that need the internet replaced, so a server
## and two clients can run on one machine over real UDP sockets:
##   - redeeming a game ticket (normally an HTTPS call to Supabase) accepts "TESTTICKET-<name>-..."
##   - saving the match result to Supabase is skipped
## Everything else (RPCs, rooms, input, hit validation, snapshots, reconciliation) is production code.
## This file lives in tests/ and is never loaded by the game.


## The older online scripts play the moment they enter a room; the warm-up and countdown are tested by
## scripts that set TEST_PREMATCH=1.
func _default_prematch_enabled() -> bool:
	return OS.get_environment("TEST_PREMATCH") == "1"


func _redeem_game_ticket(ticket: String) -> Dictionary:
	var parts := ticket.split("-")
	if parts.size() < 3 or parts[0] != "TESTTICKET":
		return {"ok": false}
	var who := parts[1]
	if who.begins_with("slow"):
		# A slow identity service: lets a test disconnect while the server is still checking the ticket.
		await get_tree().create_timer(1.5).timeout
	return {
		"ok": true, "user_id": "test-user-" + who,
		"profile": {"display_name": "Test" + who, "avatar_color_id": "color_cyan"},
		"stats": {}, "session_token": "test-session-" + who,
	}


func _persist_session_result(_user_id: String, _session: Dictionary) -> void:
	return

func _persist_result_values(_user_id: String, _session_token: String, _score: int, _xp: int, _collections: Array, _kills: int, _deaths: int, _damage_dealt: float, _shots_fired: int, _shots_hit: int, _playtime_seconds: int, _outcome: String, _mastery_blaster_xp: int, _mastery_grenade_xp: int) -> bool:
	return true


## The production picker puts players on opposite sides of the 100 m Citadel, behind walls, which is
## right for the game but useless for a shooting test. The test keeps both players together on the
## open plaza (3 m apart, clear line of sight); the picker itself is covered by tests/test_spawn_selection.gd.
func _pick_spawn(room_code: String, player: Node, _salt: int) -> Vector3:
	var others := 0
	var members: Dictionary = _rooms.get(room_code, {}).get("members", {})
	for uid in members.keys():
		var other_peer := int(members[uid])
		if _server_players.has(other_peer) and _server_players[other_peer] != player and not _server_players[other_peer].is_dead:
			others += 1
	return Vector3(-1.5 + 3.0 * float(others), 1.5, 14.0)


## A short round for the tests that need a round to end (ABUSE_ROUND_SECONDS); production rooms are unchanged.
func _new_room(code: String, owner_uid: String, public_room: bool, mode: String = "ffa", map_index: int = 4) -> Dictionary:
	var room := super(code, owner_uid, public_room, mode, map_index)
	var seconds := float(OS.get_environment("ABUSE_ROUND_SECONDS"))
	if seconds > 0.0:
		room.round_left = seconds
	return room


## Competitive rounds start on the real team spawns, 100 m apart behind walls. With COMP_TEST_PLAZA_SPAWNS=1
## (set by tests/run_competitive_test.sh) both teams start 3 m apart on the plaza so a shooting test can
## finish a round; the real spawns are covered by tests/test_competitive_room.gd.
func _comp_spawn_for(map_index: int, team: String, slot: int) -> Vector3:
	if OS.get_environment("COMP_TEST_PLAZA_SPAWNS") == "1":
		return Vector3(-1.5 + 3.0 * float(1 if team == "blue" else 0), 1.5, 14.0 - 2.0 * float(slot))
	return super(map_index, team, slot)
