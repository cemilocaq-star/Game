extends SceneTree
## Measures the Citadel's outer bounds and scans for straight corridors a herd can run through without touching
## solid geometry (body height 0.3..2.2 m, given half width). Prints the clear lanes along X (east-west) and along Z.
##   godot --headless --path . --script tools/qa/find_stampede_lanes.gd
const CITADEL := preload("res://scripts/maps/map_citadel.gd")
const HALF_WIDTH := 1.5


func _initialize() -> void:
	call_deferred("_run")


func _clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	for y in [0.35, 0.9, 1.5]:
		var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * y, to + Vector3.UP * y, 1)
		if not space.intersect_ray(query).is_empty():
			return false
	return true


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	CITADEL.build(holder, true)
	var bounds := AABB()
	var first := true
	var stack: Array[Node] = [holder]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if node is MeshInstance3D and node.mesh != null:
			var box: AABB = node.global_transform * node.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
	print("BOUNDS min=%s max=%s" % [str(bounds.position), str(bounds.end)])
	await physics_frame
	await physics_frame
	var space := holder.get_world_3d().direct_space_state
	# Longest unobstructed stretch per line (ray every 0.25 m of travel is not needed: cast once per stretch).
	for axis in ["x", "z"]:
		var best: Array = []
		var value := -46.0 if axis == "x" else -78.0
		var stop := 46.0 if axis == "x" else 78.0
		while value <= stop:
			var longest := 0.0
			var longest_from := 0.0
			var cursor := -76.0 if axis == "x" else -44.0
			var limit := 76.0 if axis == "x" else 44.0
			var segment_start := cursor
			while cursor <= limit:
				var blocked := false
				for offset in [-HALF_WIDTH, 0.0, HALF_WIDTH]:
					var a := Vector3(cursor, 0, value + offset) if axis == "x" else Vector3(value + offset, 0, cursor)
					var b := Vector3(cursor + 1.0, 0, value + offset) if axis == "x" else Vector3(value + offset, 0, cursor + 1.0)
					if not _clear(space, a, b):
						blocked = true
						break
				if blocked:
					if cursor - segment_start > longest:
						longest = cursor - segment_start
						longest_from = segment_start
					segment_start = cursor + 1.0
				cursor += 1.0
			if cursor - segment_start > longest:
				longest = cursor - segment_start
				longest_from = segment_start
			best.append([value, longest_from, longest])
			value += 1.0
		best.sort_custom(func(a, b): return a[2] > b[2])
		print("LANES along %s (line, from, length): %s" % [axis, str(best.slice(0, 8))])
	quit(0)
