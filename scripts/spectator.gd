extends RefCounted
## Who a dead player watches. Pure rules (tests/test_spectator.gd); main.gd owns the camera.
##
## Kill cam: right after dying you see the player who killed you (what they saw, from their eyes).
## Spectate: in team modes you can cycle through living teammates (rounds without respawn, like the
## bomb mode, are spent this way); in free-for-all through every living player. If nobody that fits is
## alive, any living player is shown so the screen is never empty while others are still playing.

## `states`: peer id -> latest state dict ({"dead": bool, "team_id": String}) of REMOTE players only.
## Returns living peers a player on `local_team` may watch, in a stable order (peer id ascending).
static func candidates(states: Dictionary, local_team: String) -> Array[int]:
	var mates: Array[int] = []
	var others: Array[int] = []
	for peer in states.keys():
		var state: Dictionary = states[peer]
		if bool(state.get("dead", false)):
			continue
		var team := str(state.get("team_id", ""))
		if local_team != "" and team == local_team:
			mates.append(int(peer))
		else:
			others.append(int(peer))
	mates.sort()
	others.sort()
	if local_team != "":
		return mates if not mates.is_empty() else others
	return others + mates


## The first thing shown after death: the killer when they are alive and known, else the first candidate
## (-1 when there is nobody to watch).
static func first_target(killer_peer: int, states: Dictionary, list: Array[int]) -> int:
	if killer_peer > 0 and states.has(killer_peer) and not bool((states[killer_peer] as Dictionary).get("dead", false)):
		return killer_peer
	return list[0] if not list.is_empty() else -1


## Next (direction +1) or previous (-1) target in `list`; keeps `current` when it is the only one.
## When `current` is no longer in the list (it died or left) the nearest slot in order is used.
static func step(list: Array[int], current: int, direction: int) -> int:
	if list.is_empty():
		return -1
	var index := list.find(current)
	if index == -1:
		return list[0] if direction >= 0 else list[list.size() - 1]
	return list[posmod(index + direction, list.size())]


## True when the target must be replaced (gone, or dead more than `grace` seconds ago).
static func needs_new_target(current: int, states: Dictionary, dead_for: float = 0.0, grace: float = 1.2) -> bool:
	if current <= 0 or not states.has(current):
		return true
	return bool((states[current] as Dictionary).get("dead", false)) and dead_for >= grace


## Camera pose from a target's eyes: position and a yaw/pitch look.
static func eye_pose(position: Vector3, yaw: float, pitch: float, sliding: bool = false) -> Dictionary:
	var eye := position + Vector3(0.0, 1.05 if sliding else 1.55, 0.0)
	var basis := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	return {"origin": eye, "basis": basis}


## "KILLED BY name  •  weapon  •  12 m" for the kill cam banner.
static func killer_line(killer_name: String, weapon_name: String, metres: float) -> String:
	var parts: Array[String] = ["KILLED BY  " + killer_name]
	if not weapon_name.is_empty():
		parts.append(weapon_name)
	if metres >= 1.0:
		parts.append("%d m" % int(round(metres)))
	return "  •  ".join(parts)
