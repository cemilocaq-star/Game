extends RefCounted
## Server-authoritative carry state of the Energy Core (IP-3, second task). Pure functions over the room dictionary
## and a `peer_id -> player` map (players expose `team_id`, `is_dead`, `global_position`), so the rules are testable
## without a network and so clients can never decide anything: they only *ask* (interact / drop) and read the result.
##
## Room keys: bomb_carrier (peer id, 0 = nobody), bomb_dropped (the core lies on the ground), bomb_drop_position,
## bomb_carry_position (the carrier's last position on the server, used when the carrier vanishes).
##
## Rules
##  * only the attackers' team ("red") may carry; at most one carrier; planting needs the carrier,
##  * pick-up: attacker, alive, within PICKUP_RANGE of the dropped core, live phase, core not planted,
##  * drop: the carrier asks, or the carrier dies / disconnects / changes team / leaves the room (the tick notices),
##  * nothing happens once the core is planted (the carry state is cleared).

const ATTACKER_TEAM := "red"
const PICKUP_RANGE := 2.5
## A core lying below this height fell out of the world: it is returned to its last safe position.
const VOID_Y := -20.0


static func fresh(room: Dictionary) -> void:
	room["bomb_carrier"] = 0
	room["bomb_dropped"] = false
	room["bomb_drop_position"] = Vector3.ZERO
	room["bomb_carry_position"] = Vector3.ZERO


static func carrier(room: Dictionary) -> int:
	return int(room.get("bomb_carrier", 0))


static func is_dropped(room: Dictionary) -> bool:
	return bool(room.get("bomb_dropped", false))


static func _member_peers(room: Dictionary) -> Dictionary:
	var peers := {}
	var members = room.get("members", {})
	if members is Dictionary:
		for uid in (members as Dictionary).keys():
			peers[int((members as Dictionary)[uid])] = true
	return peers


static func _player_ok(room: Dictionary, players: Dictionary, peer_id: int) -> bool:
	if peer_id <= 0 or not players.has(peer_id) or not _member_peers(room).has(peer_id):
		return false
	var player = players[peer_id]
	if player == null or (player is Object and not is_instance_valid(player)):
		return false
	return str(player.team_id) == ATTACKER_TEAM and not bool(player.is_dead)


## Lowest peer id among the living attackers (deterministic and the same on every server run).
static func pick_carrier(room: Dictionary, players: Dictionary) -> int:
	var best := 0
	for peer_id in _member_peers(room).keys():
		if _player_ok(room, players, int(peer_id)) and (best == 0 or int(peer_id) < best):
			best = int(peer_id)
	return best


## Start of a round: nobody has dropped anything, one living attacker carries the core.
static func assign(room: Dictionary, players: Dictionary) -> void:
	fresh(room)
	var chosen := pick_carrier(room, players)
	room["bomb_carrier"] = chosen
	if chosen > 0:
		room["bomb_carry_position"] = (players[chosen].global_position as Vector3)


static func _drop_at(room: Dictionary, position: Vector3) -> void:
	room["bomb_carrier"] = 0
	room["bomb_dropped"] = true
	room["bomb_drop_position"] = position


## One server tick. Keeps the carrier honest (alive, attacker, in the room) and drops the core where the carrier
## was when that stops being true. With no carrier and nothing dropped (a room built mid-round, the carrier
## replaced) the core goes to the best living attacker.
static func step(room: Dictionary, players: Dictionary) -> void:
	if bool(room.get("bomb_planted", false)):
		room["bomb_carrier"] = 0
		room["bomb_dropped"] = false
		return
	var who := carrier(room)
	if who > 0:
		if _player_ok(room, players, who):
			var position: Vector3 = players[who].global_position
			if position.is_finite():
				room["bomb_carry_position"] = position
		else:
			# Death keeps the player node alive, so its own position is the best; a vanished player leaves the last one.
			var drop_position: Vector3 = room.get("bomb_carry_position", Vector3.ZERO)
			if players.has(who) and players[who] != null and (not (players[who] is Object) or is_instance_valid(players[who])):
				var p: Vector3 = players[who].global_position
				if p.is_finite():
					drop_position = p
			_drop_at(room, drop_position)
	elif is_dropped(room):
		var at: Vector3 = room.get("bomb_drop_position", Vector3.ZERO)
		if not at.is_finite() or at.y < VOID_Y:
			room["bomb_dropped"] = false
			assign(room, players)
	else:
		var chosen := pick_carrier(room, players)
		if chosen > 0:
			room["bomb_carrier"] = chosen
			room["bomb_carry_position"] = players[chosen].global_position


## A player asked to pick the dropped core up. True when it was handed over.
static func try_pickup(room: Dictionary, players: Dictionary, peer_id: int) -> bool:
	if bool(room.get("bomb_planted", false)) or not is_dropped(room) or carrier(room) != 0:
		return false
	if not _player_ok(room, players, peer_id):
		return false
	var at: Vector3 = room.get("bomb_drop_position", Vector3.ZERO)
	var from: Vector3 = players[peer_id].global_position
	if not at.is_finite() or not from.is_finite() or from.distance_to(at) > PICKUP_RANGE:
		return false
	room["bomb_carrier"] = peer_id
	room["bomb_dropped"] = false
	room["bomb_carry_position"] = from
	return true


## The carrier asked to put the core down where they stand. True when it was dropped.
static func try_drop(room: Dictionary, players: Dictionary, peer_id: int) -> bool:
	if bool(room.get("bomb_planted", false)) or carrier(room) != peer_id or peer_id <= 0:
		return false
	if not _player_ok(room, players, peer_id):
		return false
	var from: Vector3 = players[peer_id].global_position
	if not from.is_finite():
		return false
	_drop_at(room, from)
	return true


## Only the carrier may start or keep a plant.
static func may_plant(room: Dictionary, peer_id: int) -> bool:
	return peer_id > 0 and carrier(room) == peer_id and not is_dropped(room) and not bool(room.get("bomb_planted", false))


## What clients are told (positions only; nothing here is ever read back from a client).
static func public_state(room: Dictionary) -> Dictionary:
	return {"carrier": carrier(room), "dropped": is_dropped(room), "position": room.get("bomb_drop_position", Vector3.ZERO) if is_dropped(room) else Vector3.ZERO}
