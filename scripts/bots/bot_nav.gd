extends RefCounted
## The walking graph practice bots follow (maps/citadel/bot_nav.json, built by tools/qa/build_bot_nav.gd from the
## real collision). Waypoints are about 2.6 m apart; a bot moves in a straight segment between two joined waypoints.

const DEFAULT_PATH := "res://maps/citadel/bot_nav.json"
const CELL := 4.0

var points := PackedVector3Array()
var adjacency: Array[PackedInt32Array] = []
var _grid: Dictionary = {} ## Vector2i -> PackedInt32Array


static func load_default() -> RefCounted:
	return load_file(DEFAULT_PATH)


static func load_file(path: String) -> RefCounted:
	var nav = load("res://scripts/bots/bot_nav.gd").new()
	if not FileAccess.file_exists(path):
		return nav
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return nav
	nav.set_graph(parsed.get("points", []), parsed.get("edges", []))
	return nav


func set_graph(raw_points: Array, raw_edges: Array) -> void:
	points.clear()
	adjacency.clear()
	_grid.clear()
	for p: Array in raw_points:
		points.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
		adjacency.append(PackedInt32Array())
	for e: Array in raw_edges:
		var a := int(e[0])
		var b := int(e[1])
		if a < 0 or b < 0 or a >= points.size() or b >= points.size():
			continue
		adjacency[a].append(b)
		adjacency[b].append(a)
	for index in range(points.size()):
		var key := _key(points[index])
		var list: PackedInt32Array = _grid.get(key, PackedInt32Array())
		list.append(index)
		_grid[key] = list


func is_ready() -> bool:
	return points.size() > 8


func size() -> int:
	return points.size()


func _key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## Closest waypoint to `p` (height counts double, so a roof is not mistaken for the street below).
func nearest(p: Vector3) -> int:
	var centre := _key(p)
	var best := -1
	var best_score := INF
	for radius in range(0, 6):
		for dx in range(-radius, radius + 1):
			for dz in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dz)) != radius:
					continue
				for index: int in _grid.get(centre + Vector2i(dx, dz), PackedInt32Array()):
					var q := points[index]
					var score := Vector2(q.x - p.x, q.z - p.z).length() + absf(q.y - p.y) * 2.0
					if score < best_score:
						best_score = score
						best = index
		if best >= 0 and best_score <= float(radius) * CELL:
			break
	return best


## A* from waypoint `from` to waypoint `to`; the waypoint indices in order (empty when unreachable).
func path(from: int, to: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	if from < 0 or to < 0 or from >= points.size() or to >= points.size():
		return result
	if from == to:
		result.append(from)
		return result
	var g := {from: 0.0}
	var came := {}
	var closed := {}
	var open: Array = [[points[from].distance_to(points[to]), from]]
	while not open.is_empty():
		var best := 0
		for i in range(1, open.size()):
			if open[i][0] < open[best][0]:
				best = i
		var node: int = open[best][1]
		open.remove_at(best)
		if node == to:
			var cursor := to
			while cursor != from:
				result.append(cursor)
				cursor = came[cursor]
			result.append(from)
			result.reverse()
			return result
		if closed.has(node):
			continue
		closed[node] = true
		for next in adjacency[node]:
			if closed.has(next):
				continue
			var cost: float = float(g[node]) + points[node].distance_to(points[next])
			if not g.has(next) or cost < float(g[next]):
				g[next] = cost
				came[next] = node
				open.append([cost + points[next].distance_to(points[to]), next])
	return result


## Waypoints reachable from `from` (flood fill): the playable component.
func reachable_from(from: int) -> Dictionary:
	var seen := {from: true}
	var stack: Array[int] = [from]
	while not stack.is_empty():
		var node: int = stack.pop_back()
		for next in adjacency[node]:
			if not seen.has(next):
				seen[next] = true
				stack.append(next)
	return seen
