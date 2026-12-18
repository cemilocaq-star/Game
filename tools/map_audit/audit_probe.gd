extends SceneTree
## Engine side of tools/map_audit/map_audit.py: builds the map in memory (read-only) and prints one line,
## `MAP_AUDIT_JSON:{...}`, with every mesh instance (world box, material, texture, collision), a normal/winding
## scan of non-primitive meshes, a collision fingerprint and a fixed set of physics line-of-sight sample rays.
##   godot --headless --path . --script tools/map_audit/audit_probe.gd
## Nothing is written to disk and the map is not modified.

const CITADEL := preload("res://scripts/maps/map_citadel.gd")
const STYLE := preload("res://scripts/maps/citadel_style.gd")
const STEP := Vector3.ONE * 0.0001
const RAY_COUNT := 600
const RAY_SEED := 20260101


func _initialize() -> void:
	call_deferred("_run")


func _r(value: float) -> float:
	return snappedf(value, 0.001)


func _v(vector: Vector3) -> Array:
	return [_r(vector.x), _r(vector.y), _r(vector.z)]


func _kind(mesh: Mesh) -> String:
	if mesh is BoxMesh:
		return "box"
	if mesh is PrismMesh:
		return "prism"
	if mesh is SphereMesh:
		return "sphere"
	if mesh is CylinderMesh:
		return "cylinder"
	if mesh is PlaneMesh or mesh is QuadMesh:
		return "plane"
	if mesh is ArrayMesh:
		return "array"
	return mesh.get_class() if mesh != null else "none"


## Triangles whose winding disagrees with their stored vertex normal (Godot front faces are clockwise, so the
## outward normal is -cross(b-a, c-a); measured in IP-3). Returns [checked, flipped].
func _winding(mesh: Mesh) -> Array:
	var checked := 0
	var flipped := 0
	for surface in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals = arrays[Mesh.ARRAY_NORMAL]
		var indices = arrays[Mesh.ARRAY_INDEX]
		if normals == null or (normals as PackedVector3Array).is_empty():
			continue
		var count: int = (indices.size() if indices != null and not indices.is_empty() else vertices.size()) / 3
		for t in range(count):
			var i0: int = indices[t * 3] if indices != null and not indices.is_empty() else t * 3
			var i1: int = indices[t * 3 + 1] if indices != null and not indices.is_empty() else t * 3 + 1
			var i2: int = indices[t * 3 + 2] if indices != null and not indices.is_empty() else t * 3 + 2
			var face := -(vertices[i1] - vertices[i0]).cross(vertices[i2] - vertices[i0])
			if face.length_squared() < 1e-12:
				continue
			checked += 1
			var normal: Vector3 = (normals as PackedVector3Array)[i0] + (normals as PackedVector3Array)[i1] + (normals as PackedVector3Array)[i2]
			if face.dot(normal) < 0.0:
				flipped += 1
	return [checked, flipped]


## Same shapes without the node path: auto-named nodes (`@StaticBody3D@123`) renumber whenever a decoration node is added,
## so the path hash changes while no shape did. This one only changes when a shape's position or size changes.
func _geometry_lines(holder: Node) -> PackedStringArray:
	var lines := PackedStringArray()
	for line in _collision_lines(holder):
		lines.append(line.split("|", false, 1)[1])
	lines.sort()
	return lines


func _collision_lines(holder: Node) -> PackedStringArray:
	var lines := PackedStringArray()
	var stack: Array = [holder]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is CollisionShape3D:
			var shape_node := node as CollisionShape3D
			lines.append("%s|%s|%s" % [holder.get_path_to(node), str(shape_node.global_transform.origin.snapped(STEP)), str(shape_node.shape.get_debug_mesh().get_aabb().size.snapped(STEP)) if shape_node.shape != null else "-"])
	return lines


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	CITADEL.build(holder, true)
	await physics_frame
	await physics_frame
	var meshes: Array = []
	var odd_meshes := {}
	var stack: Array = [holder]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if not node is MeshInstance3D:
			continue
		var instance := node as MeshInstance3D
		if instance.mesh == null:
			continue
		var global := instance.global_transform
		var aabb := instance.mesh.get_aabb()
		var material := instance.material_override as StandardMaterial3D
		var texture_kind := ""
		var texture_size := 0
		var uv_scale := 0.0
		var triplanar := false
		var emissive := false
		var color := "-"
		if material != null:
			color = material.albedo_color.to_html(false)
			triplanar = material.uv1_triplanar
			uv_scale = material.uv1_scale.x
			emissive = material.emission_enabled
			if material.albedo_texture != null:
				texture_size = material.albedo_texture.get_width()
		var body := instance.get_parent()
		var solid := body is CollisionObject3D
		var kind := _kind(instance.mesh)
		var entry := {
			"path": str(holder.get_path_to(instance)), "kind": kind,
			"origin": _v(global.origin), "x": _v(global.basis.x), "y": _v(global.basis.y), "z": _v(global.basis.z),
			"local_centre": _v(aabb.get_center()), "local_size": _v(aabb.size),
			"color": color, "texture": texture_size, "uv_scale": _r(uv_scale), "triplanar": triplanar, "emissive": emissive, "solid": solid,
			"cast_shadow": instance.cast_shadow,
		}
		meshes.append(entry)
		if kind == "array" or kind == "other":
			var key := str(instance.mesh.get_rid())
			if not odd_meshes.has(key):
				odd_meshes[key] = {"path": entry.path, "winding": _winding(instance.mesh)}
	# The built-in primitives are known-good; STYLE.low_* meshes are custom ArrayMeshes and get the winding scan.
	var style_meshes := {}
	style_meshes["low_cylinder"] = {"winding": _winding(STYLE.low_cylinder())}
	style_meshes["low_sphere"] = {"winding": _winding(STYLE.low_sphere())}
	# Fixed physics line-of-sight sample: same rays every run; the audit stores the result so a visual change can be compared.
	var rng := RandomNumberGenerator.new()
	rng.seed = RAY_SEED
	var space := root.get_world_3d().direct_space_state
	var blocked := 0
	var ray_bits := PackedByteArray()
	var half := CITADEL.SIZE * 0.5
	for _i in range(RAY_COUNT):
		var a := Vector3(rng.randf_range(-half.x, half.x), rng.randf_range(0.5, 1.8), rng.randf_range(-half.y, half.y))
		var b := Vector3(rng.randf_range(-half.x, half.x), rng.randf_range(0.5, 1.8), rng.randf_range(-half.y, half.y))
		var query := PhysicsRayQueryParameters3D.create(a, b)
		query.collision_mask = 0xFFFFFFFF
		var hit := space.intersect_ray(query)
		ray_bits.append(1 if not hit.is_empty() else 0)
		if not hit.is_empty():
			blocked += 1
	var lines := _collision_lines(holder)
	var out := {
		"size": [CITADEL.SIZE.x, CITADEL.SIZE.y],
		"meshes": meshes,
		"odd_meshes": odd_meshes.values(),
		"style_meshes": style_meshes,
		"collision": {"shapes": lines.size(), "sha256": "\n".join(lines).sha256_text(), "geometry_sha256": "\n".join(_geometry_lines(holder)).sha256_text()},
		"los": {"rays": RAY_COUNT, "seed": RAY_SEED, "blocked": blocked, "sha256": ray_bits.hex_encode().sha256_text()},
		"tile_metres": {},
	}
	for kind_name in ["cobble", "ground", "stone", "leaf", "wood", "plaster", "tile", "brick"]:
		out.tile_metres[kind_name] = STYLE.tile_metres(kind_name)
	print("MAP_AUDIT_JSON:" + JSON.stringify(out))
	quit(0)
