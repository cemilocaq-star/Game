extends SceneTree
## Offline practice bots, on the real Citadel collision: hit maths, the walking graph (every stored edge is a
## clear straight walk), and a simulated fight (bots walk, see, shoot, die, respawn; the player's shots count).

const LAYOUT := preload("res://scripts/arena_layout.gd")
const BOTS := preload("res://scripts/bots/practice_bots.gd")
const BALLISTICS := preload("res://scripts/bots/bot_ballistics.gd")
const NAV := preload("res://scripts/bots/bot_nav.gd")

var failures: Array[String] = []
var report: Array[String] = []


class HostDouble extends Node3D:
	var local_player_name := "TESTER"
	var _round_finished := false
	var _is_loading := false
	var states := {}
	var kills: Array = []
	var fx := 0
	var practice_states := 0
	func _on_remote_player_state(id: int, state: Dictionary) -> void:
		states[id] = state
	func _on_blaster_fx_received(_id: int, _o: Vector3, _e: Vector3, _w: String) -> void:
		fx += 1
	func _on_kill_feed_received(k: String, v: String, w: String) -> void:
		kills.append([k, v, w])
	func _apply_practice_state(_s: Dictionary) -> void:
		practice_states += 1


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	_test_ballistics()
	var holder := Node3D.new()
	root.add_child(holder)
	LAYOUT.build_collision(holder, 0)
	await physics_frame
	await physics_frame
	var nav = NAV.load_default()
	_test_nav(nav)
	await _test_fight(nav)
	for line in report:
		print(line)
	if failures.is_empty():
		print("PASS: practice bots (hit maths, walking graph on the real collision, simulated fight)")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_ballistics() -> void:
	var base := Vector3(10, 0, 0)
	var ahead := BALLISTICS.ray_capsule(Vector3(0, 1.2, 0), Vector3.RIGHT, 50.0, base)
	_check(absf(ahead - 9.62) < 0.05, "a ray at chest height hits the front of the capsule at ~9.62 m (got %.3f)" % ahead)
	_check(BALLISTICS.ray_capsule(Vector3(0, 1.2, 0), Vector3.RIGHT, 5.0, base) < 0.0, "out of range is a miss")
	_check(BALLISTICS.ray_capsule(Vector3(0, 1.2, 0), Vector3(1, 0, 0.2).normalized(), 50.0, base) < 0.0, "a ray 2 m to the side misses")
	_check(BALLISTICS.ray_capsule(Vector3(0, 2.4, 0), Vector3.RIGHT, 50.0, base) < 0.0, "a ray above the head misses")
	_check(BALLISTICS.ray_capsule(Vector3(0, 0.05, 0), Vector3.RIGHT, 50.0, base) >= 0.0, "a ray at the shins hits")
	_check(BALLISTICS.ray_capsule(Vector3(10, 5, 0), Vector3.DOWN, 50.0, base) >= 0.0, "from straight above, the head is hit")
	var head := BALLISTICS.damage(20.0, Vector3(9.7, 1.7, 0), base)
	var body := BALLISTICS.damage(20.0, Vector3(9.7, 1.0, 0), base)
	_check(head > body and absf(head / body - 1.5) < 0.01, "a headshot does 1.5x (%.1f vs %.1f)" % [head, body])


func _test_nav(nav) -> void:
	_check(nav.is_ready(), "bot_nav.json loads")
	if not nav.is_ready():
		return
	var space := root.get_world_3d().direct_space_state
	var blue: int = nav.nearest(LAYOUT.spawn_position(0, "blue", 0))
	var red: int = nav.nearest(LAYOUT.spawn_position(0, "red", 0))
	_check(blue >= 0 and red >= 0, "both spawns have a waypoint")
	var reach: Dictionary = nav.reachable_from(blue)
	_check(reach.size() == nav.size(), "every waypoint is reachable from the blue spawn (%d of %d)" % [reach.size(), nav.size()])
	_check(reach.has(red), "red spawn reachable from blue spawn")
	for site in ["A", "B"]:
		var node: int = nav.nearest(LAYOUT.objective_site(0, site))
		_check(reach.has(node) and nav.points[node].distance_to(LAYOUT.objective_site(0, site)) < 4.0, "site %s has a waypoint close to it" % site)
	var route: PackedInt32Array = nav.path(blue, red)
	_check(route.size() > 20, "the route spawn to spawn is long (%d points)" % route.size())
	# Every edge: a wall-free straight walk with the floor following the line (the graph is only valid for this map).
	var bad_wall := 0
	var bad_floor := 0
	var edges := 0
	for a in range(nav.size()):
		for b: int in nav.adjacency[a]:
			if b < a:
				continue
			edges += 1
			var p: Vector3 = nav.points[a]
			var q: Vector3 = nav.points[b]
			var flat := Vector2(q.x - p.x, q.z - p.z).length()
			for height in [0.6, 1.4]:
				var query := PhysicsRayQueryParameters3D.create(p + Vector3.UP * height, q + Vector3.UP * height)
				if not space.intersect_ray(query).is_empty():
					bad_wall += 1
					break
			var samples := maxi(2, int(flat / 0.6))
			for i in range(samples + 1):
				var f := float(i) / float(samples)
				var at := p.lerp(q, f)
				var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.9, at + Vector3.DOWN * 1.2)
				var hit := space.intersect_ray(down)
				if hit.is_empty() or absf(hit.position.y - at.y) > 0.65:
					bad_floor += 1
					if bad_floor <= 3:
						print("  floor mismatch ", p, " -> ", q, " at ", at, " hit ", hit.position if not hit.is_empty() else "none")
					break
	report.append("  walking graph: %d waypoints, %d edges, %d wall-blocked, %d floor-mismatch" % [nav.size(), edges, bad_wall, bad_floor])
	_check(bad_wall == 0, "%d graph edges are blocked by a wall (rebuild with tools/qa/build_bot_nav.gd)" % bad_wall)
	_check(bad_floor == 0, "%d graph edges do not follow the floor (rebuild with tools/qa/build_bot_nav.gd)" % bad_floor)


func _test_fight(nav) -> void:
	var host := HostDouble.new()
	root.add_child(host)
	var player := CharacterBody3D.new()
	player.name = "StubPlayer"
	root.add_child(player)
	var bots = BOTS.new()
	host.add_child(bots)
	bots.setup(host, player, "normal", nav, 1234)
	_check(bots.start(), "practice starts with the real graph")
	_check(bots.bots.size() == 7, "3 allies + 4 enemies")
	_check(player.global_position.x < -55.0, "the player starts in the blue spawn")
	var start := {}
	for b in bots.bots:
		start[b.id] = b.pos
		_check(b.pos.y > -1.0 and b.pos.y < 8.0, "%s spawns on the ground (y=%.2f)" % [b.display_name, b.pos.y])
	# The player's offline shot hits an enemy placed in the open and counts.
	var enemy = bots.bots[ALLY_INDEX]
	enemy.protect_left = 0.0
	enemy.pos = bots._ground(Vector3(-40, 0.2, 0))
	enemy.has_target = false
	var shooter := Vector3(-48, 1.5, 0)
	player.global_position = shooter - Vector3.UP * 1.5
	bots.player_fighter.protect_left = 0.0
	var aim: Vector3 = (enemy.pos + Vector3.UP * 1.1 - shooter).normalized()
	var sight := PhysicsRayQueryParameters3D.create(shooter, enemy.pos + Vector3.UP * 1.1)
	_check(root.get_world_3d().direct_space_state.intersect_ray(sight).is_empty(), "test setup: clear line to the target")
	var before: float = enemy.health
	bots.on_player_shot(shooter, aim, "assault_rifle")
	_check(enemy.health < before, "an offline shot at a bot damages it (%.1f -> %.1f)" % [before, enemy.health])
	_check(bots.player_fighter.shots_hit == 1 and bots.player_fighter.shots_fired == 1, "shots fired / hit are counted")
	for i in range(40):
		if enemy.dead:
			break
		bots.on_player_shot(shooter, aim, "assault_rifle")
	_check(enemy.dead and bots.player_fighter.kills >= 1, "the bot dies after enough hits and the player is credited")
	_check(host.kills.size() >= 1 and host.kills[0][0] == "TESTER", "the kill feed names the player")
	_check(enemy.respawn_left > 0.0, "the dead bot waits to respawn")
	# Run the simulation: 150 s at 60 Hz.
	player.global_position = bots._ground(LAYOUT.spawn_position(0, "blue", 3))
	var travelled := {}
	var last := {}
	for b in bots.bots:
		travelled[b.id] = 0.0
		last[b.id] = b.pos
	var min_y := 100.0
	for tick in range(150 * 60):
		bots._physics_process(1.0 / 60.0)
		if tick % 30 == 0:
			for b in bots.bots:
				travelled[b.id] += Vector2(b.pos.x - last[b.id].x, b.pos.z - last[b.id].z).length() if not b.dead else 0.0
				last[b.id] = b.pos
				min_y = minf(min_y, b.pos.y)
				_check(absf(b.pos.x) < 90.0 and absf(b.pos.z) < 60.0, "%s stays on the map (%s)" % [b.display_name, str(b.pos)])
	var walkers := 0
	var total_damage := 0.0
	var deaths := 0
	for b in bots.bots:
		if float(travelled[b.id]) > 40.0:
			walkers += 1
		total_damage += b.damage_dealt
		deaths += b.deaths
	report.append("  fight: %d of 7 bots walked >40 m in 150 s, damage dealt %.0f, bot deaths %d, bot shots (fx) %d, kill-feed lines %d, lowest y %.2f" % [walkers, total_damage, deaths, host.fx, host.kills.size(), min_y])
	_check(walkers >= 5, "most bots roam the map (%d of 7 walked more than 40 m)" % walkers)
	_check(host.fx > 20, "bots shoot at each other and the player (%d shots)" % host.fx)
	_check(total_damage > 100.0, "shots do damage (%.0f)" % total_damage)
	_check(deaths >= 2, "bots die in the fight (%d deaths)" % deaths)
	_check(min_y > -3.0, "no bot fell through the floor (lowest y %.2f)" % min_y)
	var alive := 0
	for b in bots.bots:
		if not b.dead:
			alive += 1
	_check(alive >= 3, "bots respawn (%d alive at the end)" % alive)
	_check(host.practice_states > 5 and host.states.size() == 7, "the HUD and the remote avatars are fed")
	var state: Dictionary = host.states[bots.bots[0].id]
	for key in ["display_name", "position", "yaw", "health", "dead", "team_id", "equipped_weapon_id", "outfit_id"]:
		_check(state.has(key), "bot state carries %s" % key)
	bots.stop()


const ALLY_INDEX := 3 ## the first enemy (3 allies come first)
