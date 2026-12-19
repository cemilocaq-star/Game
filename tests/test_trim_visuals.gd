extends SceneTree
## IP-5: plinth and cornice trim. Pure rendering. Checks: unit meshes are closed-correct (winding agrees with normals, the plinth has no
## bottom), the pass is idempotent, pieces carry no body / shape / light / particle, pieces stay within a few centimetres of the wall
## (never inside the wall's own top plane), thin / short / low pieces are skipped, the real Citadel keeps its collision shape count
## and a bounded piece count, and the static batcher folds the trim into the walls' batches (no new materials look).

const TRIM := preload("res://scripts/maps/trim_visuals.gd")
const STYLE := preload("res://scripts/maps/citadel_style.gd")
const BATCHER := preload("res://scripts/static_world_batcher.gd")
const MAP_WORLD := preload("res://scripts/map_world_builder.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _wall(root_node: Node3D, node_name: String, size: Vector3, pos: Vector3, kind: String = "stone", colour: Color = Color("#CF9B74")) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	STYLE.texture_material(material, kind)
	mesh.material_override = material
	body.add_child(mesh)
	root_node.add_child(body)
	return body


func _winding_ok(mesh: ArrayMesh) -> bool:
	var data := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		var geometric := (b - a).cross(c - a).normalized()
		# Godot: clockwise = front, so the cross product of a front-facing triangle points away from the normal.
		if geometric.dot(normals[indices[i]]) > -0.99:
			return false
	return true


func _triangles(mesh: ArrayMesh) -> int:
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


func _count(node: Node, cls: String) -> int:
	return node.find_children("*", cls, true, false).size()


func _run() -> void:
	_check(_winding_ok(TRIM._plinth()), "plinth: every triangle faces along its normal (clockwise front)")
	_check(_winding_ok(TRIM._cornice()), "cornice: every triangle faces along its normal")
	_check(_triangles(TRIM._plinth()) == 10, "plinth is five faces, 10 triangles (got %d)" % _triangles(TRIM._plinth()))
	_check(_triangles(TRIM._cornice()) == 12, "cornice is six faces, 12 triangles (got %d)" % _triangles(TRIM._cornice()))
	for v: Vector3 in TRIM._plinth().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		_check(v.y > -0.5 or absf(v.x) <= 0.5, "plinth mesh inside unit box")
	var down := 0
	for n: Vector3 in TRIM._plinth().surface_get_arrays(0)[Mesh.ARRAY_NORMAL]:
		if n.y < -0.5:
			down += 1
	_check(down == 0, "plinth has no bottom face")

	# --- fake map
	var map := Node3D.new()
	root.add_child(map)
	_wall(map, "Tall", Vector3(8, 4, 0.6), Vector3(0, 2, 0))
	_wall(map, "Fence", Vector3(8, 1.0, 0.3), Vector3(20, 0.5, 0))
	_wall(map, "Post", Vector3(0.2, 4, 0.2), Vector3(30, 2, 0))
	_wall(map, "Stub", Vector3(0.8, 4, 0.5), Vector3(40, 2, 0))
	_wall(map, "Lintel", Vector3(2, 1.0, 0.6), Vector3(50, 3.2, 0))
	_wall(map, "Raised", Vector3(6, 3, 0.6), Vector3(60, 6.5, 0))
	_wall(map, "Hoarding", Vector3(8, 4, 0.6), Vector3(80, 2, 0), "wood")
	var rotated := _wall(map, "Rot", Vector3(6, 4, 0.6), Vector3(70, 2, 0))
	rotated.rotation.y = 0.4
	var before_shapes := _count(map, "CollisionShape3D")
	var result: Dictionary = TRIM.apply(map, 2)
	# Tall: plinth + cornice. Lintel (top 3.7): cornice only (needs height >= 0.56 -> 1.0 ok), not grounded. Raised: bottom 5, cornice only.
	_check(result.plinths == 1, "one grounded wall gets a plinth (got %d)" % result.plinths)
	_check(result.cornices == 3, "tall wall, lintel and raised wall get a cornice (got %d)" % result.cornices)
	_check(_count(map, "CollisionShape3D") == before_shapes, "no collision shape added")
	var holder := map.get_node(TRIM.ROOT_NAME)
	_check(_count(holder, "CollisionObject3D") == 0 and _count(holder, "Light3D") == 0 and _count(holder, "GPUParticles3D") == 0 and _count(holder, "CPUParticles3D") == 0, "trim has no body / light / particles")
	var again: Dictionary = TRIM.apply(map, 2)
	_check(again.plinths == result.plinths and again.cornices == result.cornices and map.get_children().filter(func(n): return n.name == TRIM.ROOT_NAME).size() == 1, "second apply adds nothing")
	var plinth := holder.get_node("Plinth_Tall") as MeshInstance3D
	var cornice := holder.get_node("Cornice_Tall") as MeshInstance3D
	_check(absf(plinth.scale.x - (8.0 + 2.0 * TRIM.PLINTH_OUT)) < 1e-4 and absf(plinth.scale.y - TRIM.PLINTH_HEIGHT) < 1e-4, "plinth size follows the wall")
	_check(absf(plinth.position.y - TRIM.PLINTH_HEIGHT * 0.5) < 1e-4, "plinth sits on the ground")
	var wall_top := 4.0
	_check(cornice.position.y + cornice.scale.y * 0.5 <= wall_top - TRIM.CORNICE_DROP + 1e-4, "cornice top stays %.2f m under the wall top (no shared plane)" % TRIM.CORNICE_DROP)
	_check(cornice.position.y - cornice.scale.y * 0.5 > 0.5, "cornice is above the plinth")
	_check(TRIM.PLINTH_OUT <= 0.1 and TRIM.CORNICE_OUT <= 0.2, "protrusion stays small")
	var tint_plinth := ((plinth.material_override as StandardMaterial3D).albedo_color).get_luminance()
	var tint_cornice := ((cornice.material_override as StandardMaterial3D).albedo_color).get_luminance()
	_check(tint_plinth < tint_cornice, "plinth darker than cornice")
	_check(holder.get_node_or_null("Plinth_Fence") == null and holder.get_node_or_null("Cornice_Fence") == null, "low fence is skipped")
	_check(holder.get_node_or_null("Plinth_Post") == null, "thin post is skipped")
	_check(holder.get_node_or_null("Plinth_Stub") == null and holder.get_node_or_null("Cornice_Stub") == null, "short stub is skipped")
	_check(holder.get_node_or_null("Plinth_Rot") == null, "rotated box is skipped")
	_check(holder.get_node_or_null("Plinth_Hoarding") == null and holder.get_node_or_null("Cornice_Hoarding") == null, "wooden hoarding gets no trim")
	var none := Node3D.new()
	root.add_child(none)
	_wall(none, "Tall", Vector3(8, 4, 0.6), Vector3.ZERO)
	_check(TRIM.apply(none, 0).cornices == 0 and none.get_node_or_null(TRIM.ROOT_NAME) == null, "quality 0 adds nothing")
	var cheap := Node3D.new()
	root.add_child(cheap)
	_wall(cheap, "Tall", Vector3(8, 4, 0.6), Vector3(0, 2, 0))
	var cheap_result: Dictionary = TRIM.apply(cheap, 1)
	_check(cheap_result.plinths == 0 and cheap_result.cornices == 1, "quality 1 = cornice only")

	# --- the batcher folds the trim into the walls' own batches: same number of batches as the same map without trim
	var plain := Node3D.new()
	root.add_child(plain)
	for spec in [["Tall", Vector3(8, 4, 0.6), Vector3(0, 2, 0)], ["Fence", Vector3(8, 1.0, 0.3), Vector3(20, 0.5, 0)], ["Raised", Vector3(6, 3, 0.6), Vector3(60, 6.5, 0)], ["Lintel", Vector3(2, 1.0, 0.6), Vector3(50, 3.2, 0)]]:
		_wall(plain, spec[0], spec[1], spec[2])
	_wall(plain, "Hoarding", Vector3(8, 4, 0.6), Vector3(80, 2, 0), "wood")
	var trimmed := Node3D.new()
	root.add_child(trimmed)
	for spec in [["Tall", Vector3(8, 4, 0.6), Vector3(0, 2, 0)], ["Fence", Vector3(8, 1.0, 0.3), Vector3(20, 0.5, 0)], ["Raised", Vector3(6, 3, 0.6), Vector3(60, 6.5, 0)], ["Lintel", Vector3(2, 1.0, 0.6), Vector3(50, 3.2, 0)]]:
		_wall(trimmed, spec[0], spec[1], spec[2])
	_wall(trimmed, "Hoarding", Vector3(8, 4, 0.6), Vector3(80, 2, 0), "wood")
	TRIM.apply(trimmed, 2)
	var plain_merge := BATCHER.merge_static(plain)
	var trim_merge := BATCHER.merge_static(trimmed)
	_check(trim_merge.merged > plain_merge.merged, "batcher took the trim pieces as well (%d vs %d)" % [trim_merge.merged, plain_merge.merged])
	_check(trim_merge.batches == plain_merge.batches, "trim adds no batch, so no draw call (%d vs %d batches)" % [trim_merge.batches, plain_merge.batches])

	# --- real Citadel
	var holder_world := Node3D.new()
	root.add_child(holder_world)
	var world: Node3D = MAP_WORLD.build(holder_world, 0)
	var shapes := _count(world, "CollisionShape3D")
	var real: Dictionary = TRIM.apply(world, 2)
	print("TRIM Citadel plinths=%d cornices=%d triangles=%d" % [real.plinths, real.cornices, real.triangles])
	_check(_count(world, "CollisionShape3D") == shapes, "Citadel: collision shape count unchanged (%d)" % shapes)
	_check(real.plinths >= 60 and real.cornices >= 80, "Citadel: trim found on its walls (plinths %d cornices %d)" % [real.plinths, real.cornices])
	_check(real.triangles <= 8000, "Citadel: trim budget <= 8000 triangles (got %d)" % real.triangles)
	_check(_count(world.get_node(TRIM.ROOT_NAME), "CollisionObject3D") == 0, "Citadel: trim has no collision objects")
	var real_batches := BATCHER.merge_static(world)
	var trim_left := world.get_node_or_null(TRIM.ROOT_NAME)
	_check(trim_left == null or trim_left.get_child_count() == 0, "Citadel: every trim piece merged into a batch")

	print("TRIM TEST %s (%d failures)" % ["PASS" if failures.is_empty() else "FAIL", failures.size()])
	for failure in failures:
		print("  FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
