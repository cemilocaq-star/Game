extends SceneTree
## Shotgun pellets on the server: every pellet is its own ray (world first, then the lag-compensated
## capsules), the cone gets wider with distance, and a point-blank blast adds up to a kill.

const NETWORK_SCRIPT := preload("res://scripts/oxenwar_network.gd")
const CATALOG := preload("res://scripts/weapon_catalog.gd")
const WEAPON_FEEL := preload("res://scripts/weapon_feel.gd")
const NET_SYNC := preload("res://scripts/net_sync.gd")
const SERVER_PLAYER := preload("res://scripts/oxenwar_server_player.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func _hits_at(network: Node, shooter: Node3D, distance: float, id: String, count: int) -> int:
	var entry: Dictionary = CATALOG.data(id)
	var hits := 0
	var origin := Vector3(0.0, 1.5, 0.0)
	var typed: Array[int] = [0, 1]
	var exclude: Array[RID] = []
	var target = network.get("_server_players")[1]
	target.global_position = Vector3(0.0, 0.0, -distance)
	for pellet in range(count):
		var direction: Vector3 = WEAPON_FEEL.apply_spread(Vector3(0, 0, -1), float(entry.pellet_spread_deg))
		var traced: Dictionary = network.call("_trace_pellet", shooter, origin, direction, float(entry.range), exclude, typed, 0, 0)
		if int(traced.target_peer) == 1:
			hits += 1
	return hits


func _run() -> void:
	var network := Node.new()
	network.set_script(NETWORK_SCRIPT)
	network.name = "OxenWarNet"
	root.add_child(network)
	var shooter = SERVER_PLAYER.new()
	var target = SERVER_PLAYER.new()
	root.add_child(shooter)
	root.add_child(target)
	var players: Dictionary = network.get("_server_players")
	players[0] = shooter
	players[1] = target
	for index in range(5):
		await physics_frame

	var origin := Vector3(0.0, 1.5, 0.0)
	var exclude: Array[RID] = []
	var peers: Array[int] = [0, 1]
	target.global_position = Vector3(0.0, 0.0, -10.0)
	var straight: Dictionary = network.call("_trace_pellet", shooter, origin, Vector3(0, 0, -1), 60.0, exclude, peers, 0, 0)
	_check(int(straight.target_peer) == 1, "a pellet straight at a player hits them")
	_check(absf(origin.distance_to(straight.endpoint) - (10.0 - NET_SYNC.PLAYER_RADIUS)) < 0.1, "the hit ends on the capsule surface (%f)" % origin.distance_to(straight.endpoint))
	var wide: Dictionary = network.call("_trace_pellet", shooter, origin, Vector3(sin(deg_to_rad(12.0)), 0, -cos(deg_to_rad(12.0))), 60.0, exclude, peers, 0, 0)
	_check(int(wide.target_peer) == -1 and origin.distance_to(wide.endpoint) > 59.0, "a pellet 12 degrees off misses and flies its full range")
	var self_peers: Array[int] = [0]
	var ignore_self: Dictionary = network.call("_trace_pellet", shooter, origin, Vector3(0, 0, -1), 60.0, exclude, self_peers, 0, 0)
	_check(int(ignore_self.target_peer) == -1, "a pellet never hits the shooter or someone outside the room")
	target.is_dead = true
	var dead: Dictionary = network.call("_trace_pellet", shooter, origin, Vector3(0, 0, -1), 60.0, exclude, peers, 0, 0)
	_check(int(dead.target_peer) == -1, "pellets pass through a dead player")
	target.is_dead = false

	# The cone: close up most pellets land, far away few do.
	for id in ["pump_shotgun", "combat_shotgun", "double_barrel"]:
		var near := _hits_at(network, shooter, 4.0, id, 300)
		var far := _hits_at(network, shooter, 30.0, id, 300)
		_check(near > far * 2, "%s: more pellets land at 4 m than at 30 m (%d vs %d)" % [id, near, far])
		_check(near > 150, "%s: at close range most pellets land (%d of 300)" % [id, near])
		_check(far < near, "%s: damage falls off with distance through the cone" % id)

	# Numbers: a point-blank blast of the strongest shotgun kills, a distant one does not.
	var blast := CATALOG.full_damage("double_barrel")
	_check(blast >= SERVER_PLAYER.MAX_HEALTH, "all pellets of the double barrel add up to a kill (%f)" % blast)
	var typical_far := float(CATALOG.data("double_barrel").damage) * float(_hits_at(network, shooter, 30.0, "double_barrel", 300)) / 300.0 * float(CATALOG.data("double_barrel").pellets)
	_check(typical_far < SERVER_PLAYER.MAX_HEALTH, "a blast from 30 m does not kill on average (%f)" % typical_far)

	if failures.is_empty():
		print("PASS: shotgun pellets are traced one by one on the server and spread with distance")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
