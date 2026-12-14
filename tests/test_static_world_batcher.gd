extends SceneTree
const BATCH := preload("res://scripts/static_world_batcher.gd")
const WORLD := preload("res://scripts/map_world_builder.gd")
var failures: Array[String] = []
func check(value: bool, message: String) -> void:
	if not value: failures.append(message)
func _initialize() -> void:
	call_deferred("run")


static func _key(point: Vector3) -> Vector3i:
	return Vector3i((point * 200.0).round())


## Every drawn mesh under `world`: corner position -> colours seen there, triangle count and overall bounds.
func _shape_of(world: Node3D) -> Dictionary:
	var corners: Dictionary = {}
	var triangles := 0
	var bounds := AABB()
	var first := true
	var inverse := world.global_transform.affine_inverse()
	for node: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		var material := node.material_override as StandardMaterial3D
		var pose := inverse * node.global_transform
		for surface in node.mesh.get_surface_count():
			var data: Array = node.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var indices := PackedInt32Array()
			if data[Mesh.ARRAY_INDEX] != null:
				indices = data[Mesh.ARRAY_INDEX]
			triangles += (indices.size() if not indices.is_empty() else vertices.size()) / 3
			var colors := PackedColorArray()
			if data[Mesh.ARRAY_COLOR] != null:
				colors = data[Mesh.ARRAY_COLOR]
			for i in vertices.size():
				var at := pose * vertices[i]
				var color := colors[i] if not colors.is_empty() else material.albedo_color
				var key := _key(at)
				if not corners.has(key): corners[key] = []
				corners[key].append(color)
				if first:
					bounds = AABB(at, Vector3.ZERO)
					first = false
				else:
					bounds = bounds.expand(at)
	return {"corners": corners, "triangles": triangles, "bounds": bounds}


static func _has_color(colors: Array, wanted: Color) -> bool:
	for color: Color in colors:
		if absf(color.r - wanted.r) < 0.01 and absf(color.g - wanted.g) < 0.01 and absf(color.b - wanted.b) < 0.01:
			return true
	return false


## Low flat pieces of different look whose top faces share a plane flicker against each other (bounds based).
func _coplanar_floor_pairs(world: Node3D) -> Array[String]:
	var boxes: Array = []
	for node: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if node.global_transform.basis.y.normalized().y > 0.999:
			var bounds: AABB = node.global_transform * node.mesh.get_aabb()
			if bounds.end.y <= 1.0 and bounds.size.y <= 0.1:
				boxes.append({"bounds": bounds, "name": str(node.get_parent().name), "material": node.material_override})
	var pairs: Array[String] = []
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			var p: AABB = boxes[i].bounds
			var q: AABB = boxes[j].bounds
			if absf(p.end.y - q.end.y) > 0.002 or boxes[i].material == boxes[j].material: continue
			var width := minf(p.end.x, q.end.x) - maxf(p.position.x, q.position.x)
			var depth := minf(p.end.z, q.end.z) - maxf(p.position.z, q.position.z)
			if width > 0.05 and depth > 0.05 and width * depth >= 0.1:
				pairs.append("%s/%s" % [boxes[i].name, boxes[j].name])
	return pairs


func run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var world := WORLD.build(host, 0)
	var solids := world.find_children("*", "CollisionShape3D", true, false)
	var server_world := WORLD.build(host, 0, false)
	check(server_world.find_children("*", "CollisionShape3D", true, false).size() == solids.size(), "server and client collision counts match")
	server_world.queue_free()
	var meshes_before := world.find_children("*", "MeshInstance3D", true, false).size()
	var flicker := _coplanar_floor_pairs(world)
	check(flicker.is_empty(), "floor pieces in one plane would flicker: %s" % str(flicker))
	var before := _shape_of(world)
	var started := Time.get_ticks_usec()
	var result := BATCH.merge_static(world)
	var merge_ms := float(Time.get_ticks_usec() - started) / 1000.0
	var meshes_after := world.find_children("*", "MeshInstance3D", true, false).size()
	var after := _shape_of(world)
	check(world.find_children("*", "CollisionShape3D", true, false).size() == solids.size(), "collision count preserved")
	check(int(after.triangles) == int(before.triangles), "no triangle lost or added (%d -> %d)" % [before.triangles, after.triangles])
	check((after.bounds as AABB).position.is_equal_approx((before.bounds as AABB).position) and (after.bounds as AABB).size.is_equal_approx((before.bounds as AABB).size), "drawn bounds unchanged")
	var missing := 0
	var recoloured := 0
	for key: Vector3i in before.corners:
		var found: Array = []
		# A corner that lands on a rounding boundary may move to the neighbouring key.
		for dx in [0, -1, 1]:
			for dy in [0, -1, 1]:
				for dz in [0, -1, 1]:
					found.append_array(after.corners.get(key + Vector3i(dx, dy, dz), []))
		if found.is_empty():
			missing += 1
			continue
		for color: Color in before.corners[key]:
			if not _has_color(found, color):
				recoloured += 1
				break
	check(missing == 0, "%d corners moved or vanished" % missing)
	check(recoloured == 0, "%d corners lost their colour" % recoloured)
	var textured := 0
	var bad_normals := 0
	for batch: MeshInstance3D in world.find_children(BATCH.PREFIX + "*", "MeshInstance3D", true, false):
		var material := batch.material_override as StandardMaterial3D
		check(material.vertex_color_use_as_albedo and material.albedo_color == Color.WHITE, "merged material takes its colour from the vertices")
		if material.albedo_texture != null:
			check(material.uv1_triplanar and material.uv1_world_triplanar, "textured batches use world triplanar mapping")
			textured += 1
		for normal: Vector3 in batch.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]:
			if absf(normal.length() - 1.0) > 0.02:
				bad_normals += 1
	check(bad_normals == 0, "%d normals are not unit length" % bad_normals)
	check(textured >= 5, "textured surfaces are merged (%d textured batches)" % textured)
	check(meshes_after * 3 < meshes_before + 2700, "far fewer drawn nodes (%d meshes)" % meshes_after)
	check(int(result.draws_saved) > 2000, "the map's pieces became a few hundred batches at most (%s)" % str(result))
	check(int(result.batches) < 160, "batch count stays bounded (%d)" % int(result.batches))
	print("BATCH batches=%d merged=%d materials=%d saved_draws=%d meshes=%d->%d triangles=%d colliders=%d merge_ms=%.0f" % [result.batches, result.merged, result.materials, result.draws_saved, meshes_before, meshes_after, after.triangles, solids.size(), merge_ms])
	var second := BATCH.merge_static(world)
	check(int(second.merged) == 0 and int(second.batches) == 0, "merging twice changes nothing")
	host.free()
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("PASS: static merging preserves geometry, colours and collisions on the Citadel District")
	quit(0 if failures.is_empty() else 1)
