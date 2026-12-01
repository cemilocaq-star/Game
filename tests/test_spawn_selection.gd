extends SceneTree
## Spawn rules: no stacking, far from and out of sight of enemies, 2 s protection after respawn that
## ends when the player shoots, and the server picks real spawns for peers with large ids.

const SELECTOR := preload("res://scripts/spawn_selector.gd")
const ARENA_LAYOUT := preload("res://scripts/arena_layout.gd")
const NETWORK_SCRIPT := preload("res://scripts/oxenwar_network.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_selector()
	_test_candidates()
	await _test_server()
	if failures.is_empty():
		print("PASS: spawn selection avoids enemies, sight lines and stacking; spawn protection works")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_selector() -> void:
	var far := Vector3(-44.0, 1.5, 0.0)
	var near := Vector3(44.0, 1.5, 0.0)
	var enemy := Vector3(40.0, 0.0, 0.0)
	var open := func(_a: Vector3, _b: Vector3) -> bool: return false
	_check("picks the point farthest from the enemy", SELECTOR.pick([near, far], [enemy], [], open) == far)
	# Equal distance, but one point is seen by the enemy: the hidden one wins.
	var seen := Vector3(0.0, 1.5, 10.0)
	var hidden := Vector3(0.0, 1.5, -10.0)
	var sees_only_seen := func(from: Vector3, _to: Vector3) -> bool: return from.z > 0.0
	_check("an enemy sight line makes a point worse", SELECTOR.pick([seen, hidden], [Vector3(30.0, 0.0, 0.0)], [], sees_only_seen) == hidden)
	# A free point far away beats an occupied one.
	_check("an occupied point is avoided", SELECTOR.pick([far, near], [], [far + Vector3(0.5, -1.5, 0.0)], open) == near)
	# Different salts spread players over equally good points.
	var picks := {}
	for salt in range(4):
		picks[SELECTOR.pick([Vector3(1, 1.5, 0), Vector3(2, 1.5, 0), Vector3(3, 1.5, 0), Vector3(4, 1.5, 0)], [], [], open, salt)] = true
	_check("salts rotate between equal points (%d distinct)" % picks.size(), picks.size() == 4)
	_check("no candidates gives zero", SELECTOR.pick([], [], [], open) == Vector3.ZERO)


func _test_candidates() -> void:
	var blue := ARENA_LAYOUT.spawn_candidates(0, "blue")
	var red := ARENA_LAYOUT.spawn_candidates(0, "red")
	var ffa := ARENA_LAYOUT.spawn_candidates(0, "")
	_check("a team gets its eight points", blue.size() == 8 and red.size() == 8)
	_check("blue spawns on the blue side, red on the red side", blue.all(func(p: Vector3) -> bool: return p.x < 0.0) and red.all(func(p: Vector3) -> bool: return p.x > 0.0))
	_check("free-for-all may use both sides", ffa.size() == 16)
	var unique := {}
	for point in ffa:
		unique[point] = true
	_check("all candidate points are distinct", unique.size() == 16)


func _test_server() -> void:
	var network := Node.new()
	network.set_script(NETWORK_SCRIPT)
	network.name = "OxenWarNet"
	root.add_child(network)
	var rooms: Dictionary = network.get("_rooms")
	rooms["SPWN"] = network.call("_new_room", "SPWN", "u1", true, "ffa", 0)
	var peers := [1000011, 1000012, 1000013, 1000014]
	var users := ["u1", "u2", "u3", "u4"]
	var players := []
	for i in range(peers.size()):
		players.append(network.call("_create_server_player", peers[i], {}, {}))
		network.call("_assign_user_to_room", users[i], peers[i], "SPWN")
	for i in range(60):
		await physics_frame
	# Respawn everyone in turn, the way the server does.
	var spots: Array[Vector3] = []
	for i in range(peers.size()):
		var player = players[i]
		player.is_dead = true
		var spot: Vector3 = network.call("_pick_spawn", "SPWN", player, peers[i])
		player.respawn_at(spot)
		spots.append(spot)
	var min_gap := INF
	for a in range(spots.size()):
		for b in range(a + 1, spots.size()):
			min_gap = minf(min_gap, spots[a].distance_to(spots[b]))
	_check("four players with large peer ids do not stack (closest %.1f m)" % min_gap, min_gap > 1.5)
	# Spawn protection.
	var target = players[0]
	_check("a respawned player is protected", target.spawn_protect_left > 1.9)
	var before: float = target.health
	_check("protected players take no damage", not target.apply_damage(50.0) and is_equal_approx(target.health, before))
	target.spawn_protect_left = 0.0
	target.apply_damage(30.0)
	_check("damage applies once protection ended", is_equal_approx(target.health, before - 30.0))
	target.respawn_at(Vector3(-44.5, 1.5, 0.0))
	for i in range(150):
		await physics_frame
	_check("protection runs out by itself after about 2 s (left %.2f)" % target.spawn_protect_left, target.spawn_protect_left == 0.0)


func _check(label: String, ok: bool) -> void:
	if not ok:
		failures.append(label)
