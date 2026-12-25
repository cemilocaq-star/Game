extends SceneTree
## Builds maps/citadel/bot_nav.json: a sparse walking graph for practice bots.
##
## The fine 0.5 m graph of map_flow_analysis.gd (measured on the real collision) is reduced to waypoints about
## 2.5 m apart. Two waypoints are joined only when a plain walk between them follows the straight line (no jump,
## no drop, no detour), so a bot can move in a straight segment and never needs physics of its own.
##
## usage: godot --headless --path . --script tools/qa/build_bot_nav.gd
## tests/test_bot_nav.gd re-checks every stored edge against the live collision, so a changed map fails there.

const ANALYSIS := preload("res://scripts/map_flow_analysis.gd")
const LAYOUT := preload("res://scripts/arena_layout.gd")
const OUT := "res://maps/citadel/bot_nav.json"

const SPACING := 2.6 ## minimum distance between waypoints
const LINK_RANGE := 6.5 ## longest straight segment
const CORRIDOR := 0.85 ## the walked path must stay this close to the straight line
const DETOUR := 1.25 ## and be at most this much longer than it
const MAX_STEP := 0.55 ## rise or fall per fine edge that still counts as walking
const BODY_FLOOR := 0.45 ## floor under a segment may differ this much from the straight line
const MAX_SLOPE := 0.7 ## a segment may rise at most this much per metre (stairs, ramps)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	LAYOUT.build_collision(holder, 0)
	await physics_frame
	await physics_frame
	var analysis = ANALYSIS.new()
	analysis.half_x = LAYOUT.CITADEL.SIZE.x * 0.5
	analysis.half_z = LAYOUT.CITADEL.SIZE.y * 0.5
	analysis.build(root.get_world_3d().direct_space_state)
	var spawn := analysis.nearest_node(LAYOUT.spawn_position(0, "blue", 0))
	var members: Dictionary = analysis.strongly_connected_to(spawn).members
	# Walking-only adjacency inside the safe component.
	var walk: Dictionary = {}
	for node: int in members.keys():
		var list: Array = []
		for edge: Vector2 in analysis.adjacency[node]:
			var other := int(edge.x)
			if not members.has(other):
				continue
			var rise: float = analysis.positions[other].y - analysis.positions[node].y
			if absf(rise) > MAX_STEP:
				continue
			list.append(Vector2(other, edge.y))
		walk[node] = list
	# Waypoints: greedy, in a stable order, anchors first.
	var anchors: Array[Vector3] = []
	for team in ["blue", "red"]:
		for slot in range(8):
			anchors.append(LAYOUT.spawn_position(0, team, slot))
	for site in ["A", "B"]:
		anchors.append(LAYOUT.objective_site(0, site))
	var order: Array[int] = []
	for anchor: Vector3 in anchors:
		var near: int = analysis.nearest_node(anchor + Vector3(0, 0.2, 0))
		if near >= 0 and members.has(near):
			order.append(near)
	var rest: Array = members.keys()
	rest.sort_custom(func(a: int, b: int) -> bool:
		var pa: Vector3 = analysis.positions[a]
		var pb: Vector3 = analysis.positions[b]
		if absf(pa.z - pb.z) > 0.01:
			return pa.z < pb.z
		if absf(pa.x - pb.x) > 0.01:
			return pa.x < pb.x
		return pa.y < pb.y)
	for node: int in rest:
		order.append(node)
	var points: Array[Vector3] = []
	var point_node: Array[int] = []
	var grid: Dictionary = {}
	for node: int in order:
		var p: Vector3 = analysis.positions[node]
		if analysis.clearance[node] < 0.55:
			continue # keep waypoints off wall faces
		if _inside_solid(analysis.space, p):
			continue # the fine graph also holds spots inside thick wall boxes (floor under a wall)
		if _too_close(grid, points, p):
			continue
		grid[Vector2i(floori(p.x / SPACING), floori(p.z / SPACING))] = grid.get(Vector2i(floori(p.x / SPACING), floori(p.z / SPACING)), []) + [points.size()]
		points.append(p)
		point_node.append(node)
	print("fine nodes %d, safe %d, waypoints %d" % [analysis.node_count(), members.size(), points.size()])
	# Links.
	var node_to_point: Dictionary = {}
	for index in range(points.size()):
		node_to_point[point_node[index]] = index
	var edges: Array = []
	var seen: Dictionary = {}
	for index in range(points.size()):
		var reach := _bounded(walk, analysis, point_node[index], LINK_RANGE * DETOUR + 1.0)
		for node: int in reach.dist.keys():
			if not node_to_point.has(node):
				continue
			var other: int = node_to_point[node]
			if other <= index:
				continue
			var a: Vector3 = points[index]
			var b: Vector3 = points[other]
			var flat := Vector2(b.x - a.x, b.z - a.z).length()
			if flat > LINK_RANGE or flat < 0.5:
				continue
			if absf(b.y - a.y) > MAX_SLOPE * flat + 0.3:
				continue
			if float(reach.dist[node]) > flat * DETOUR + 0.6:
				continue
			if not _follows_line(analysis, reach.prev, node, point_node[index], a, b):
				continue
			if not _segment_ok(analysis.space, a, b):
				continue
			var key := index * 100000 + other
			if seen.has(key):
				continue
			seen[key] = true
			edges.append([index, other])
	# Waypoints that stayed disconnected from the spawn (islands) are dropped.
	var adjacency: Array = []
	adjacency.resize(points.size())
	for i in range(points.size()):
		adjacency[i] = []
	for e: Array in edges:
		adjacency[e[0]].append(e[1])
		adjacency[e[1]].append(e[0])
	var start := node_to_point.get(order[0], 0) as int
	var component: Dictionary = {start: true}
	var frontier: Array[int] = [start]
	while not frontier.is_empty():
		var current: int = frontier.pop_back()
		for next: int in adjacency[current]:
			if not component.has(next):
				component[next] = true
				frontier.append(next)
	var remap: Dictionary = {}
	var kept_points: Array = []
	for i in range(points.size()):
		if component.has(i):
			remap[i] = kept_points.size()
			kept_points.append([snappedf(points[i].x, 0.01), snappedf(points[i].y, 0.01), snappedf(points[i].z, 0.01)])
	var kept_edges: Array = []
	for e: Array in edges:
		if remap.has(e[0]) and remap.has(e[1]):
			kept_edges.append([remap[e[0]], remap[e[1]]])
	print("kept %d of %d waypoints, %d edges" % [kept_points.size(), points.size(), kept_edges.size()])
	var data := {"version": 1, "map": "citadel", "points": kept_points, "edges": kept_edges}
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	print("wrote ", OUT)
	quit(0)


func _too_close(grid: Dictionary, points: Array[Vector3], p: Vector3) -> bool:
	var cx := floori(p.x / SPACING)
	var cz := floori(p.z / SPACING)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for index: int in grid.get(Vector2i(cx + dx, cz + dz), []):
				var q: Vector3 = points[index]
				if Vector2(q.x - p.x, q.z - p.z).length() < SPACING and absf(q.y - p.y) < 1.4:
					return true
	return false


## Dijkstra over the walking graph, stopped at `limit`. Returns {dist, prev} keyed by fine node.
func _bounded(walk: Dictionary, analysis, source: int, limit: float) -> Dictionary:
	var dist: Dictionary = {source: 0.0}
	var prev: Dictionary = {source: -1}
	var open: Array = [[0.0, source]]
	while not open.is_empty():
		var best := 0
		for i in range(1, open.size()):
			if open[i][0] < open[best][0]:
				best = i
		var item: Array = open[best]
		open.remove_at(best)
		var node: int = item[1]
		if float(item[0]) > float(dist[node]):
			continue
		for edge: Vector2 in walk.get(node, []):
			var next := int(edge.x)
			var cost := float(item[0]) + edge.y
			if cost > limit:
				continue
			if not dist.has(next) or cost < float(dist[next]):
				dist[next] = cost
				prev[next] = node
				open.append([cost, next])
	return {"dist": dist, "prev": prev}


## Every fine node of the walked path lies within CORRIDOR of the straight segment a-b.
func _follows_line(analysis, prev: Dictionary, target: int, source: int, a: Vector3, b: Vector3) -> bool:
	var line := Vector2(b.x - a.x, b.z - a.z)
	var length := line.length()
	if length < 0.001:
		return true
	var node := target
	while node != -1 and node != source:
		var p: Vector3 = analysis.positions[node]
		var rel := Vector2(p.x - a.x, p.z - a.z)
		var along := rel.dot(line) / length
		var across := absf(rel.cross(line)) / length
		if across > CORRIDOR or along < -0.6 or along > length + 0.6:
			return false
		node = int(prev.get(node, -1))
	return true


## The straight segment itself: body-wide (three parallel rays) free of walls at knee and head height, and the
## floor under it stays within BODY_FLOOR of the straight line between the two waypoints.
func _segment_ok(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var along := Vector2(b.x - a.x, b.z - a.z)
	var length := along.length()
	if length < 0.001:
		return true
	var side := Vector2(-along.y, along.x).normalized() * 0.32
	for height in [0.3, 0.55, 0.9, 1.3, 1.7]:
		for offset in [-1.0, 0.0, 1.0]:
			var start := Vector3(a.x + side.x * offset, a.y + height, a.z + side.y * offset)
			var end := Vector3(b.x + side.x * offset, b.y + height, b.z + side.y * offset)
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(start, end)).is_empty():
				return false
	var samples := maxi(2, int(length / 0.5))
	for i in range(samples + 1):
		var at := a.lerp(b, float(i) / float(samples))
		var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.9, at + Vector3.DOWN * 1.2)
		var hit := space.intersect_ray(down)
		if hit.is_empty() or absf(hit.position.y - at.y) > BODY_FLOOR:
			return false
	return true


func _inside_solid(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	for height in [0.3, 0.9, 1.5]:
		var query := PhysicsPointQueryParameters3D.new()
		query.position = p + Vector3.UP * height
		query.collide_with_bodies = true
		query.collide_with_areas = false
		if not space.intersect_point(query, 1).is_empty():
			return true
	return false
