extends RefCounted
## Occluders for the big solid boxes of the arena (walls, houses, towers), so whatever stands behind them is not
## drawn. Client-side drawing only: hidden players keep moving, colliding and being simulated as before.
## Each occluder sits just inside its box, so it never hides something that should be seen past an edge.

const MIN_HEIGHT := 2.5
const MIN_LENGTH := 3.0
const SHRINK := 0.06
const NAME := "MapOccluders"
## The twelve triangles of a box whose corners are numbered by their x, y and z bits.
const FACES: Array[int] = [
	0, 2, 3, 0, 3, 1, 4, 5, 7, 4, 7, 6, 0, 1, 5, 0, 5, 4,
	2, 6, 7, 2, 7, 3, 0, 4, 6, 0, 6, 2, 1, 3, 7, 1, 7, 5,
]


## Adds one OccluderInstance3D under `parent` for the solid boxes found in `roots`. Returns how many boxes it covers.
## Must run before the static merge, which replaces the single boxes.
static func build(parent: Node3D, roots: Array) -> Dictionary:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for node: Node in roots:
		if node is Node3D:
			_collect(node, (node as Node3D).transform, vertices, indices)
	if vertices.is_empty():
		return {"node": null, "boxes": 0}
	var occluder := ArrayOccluder3D.new()
	occluder.set_arrays(vertices, indices)
	var instance := OccluderInstance3D.new()
	instance.name = NAME
	instance.occluder = occluder
	parent.add_child(instance)
	return {"node": instance, "boxes": vertices.size() / 8}


static func _collect(node: Node, transform: Transform3D, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	for child in node.get_children():
		var spatial := child as Node3D
		if spatial == null or not spatial.visible:
			continue
		var pose := transform * spatial.transform
		var mesh_node := spatial as MeshInstance3D
		if mesh_node != null and node is StaticBody3D and mesh_node.mesh is BoxMesh and _opaque(mesh_node.material_override):
			_add_box((mesh_node.mesh as BoxMesh).size, pose, vertices, indices)
		_collect(spatial, pose, vertices, indices)


static func _opaque(material: Material) -> bool:
	if material is StandardMaterial3D:
		return (material as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	return material != null # the arena's own surface shader is opaque


static func _add_box(size: Vector3, pose: Transform3D, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var scale := pose.basis.get_scale().abs()
	var world := size * scale
	if world.y < MIN_HEIGHT or maxf(world.x, world.z) < MIN_LENGTH:
		return
	var half := Vector3(
		maxf(0.0, size.x * 0.5 - SHRINK / scale.x),
		maxf(0.0, size.y * 0.5 - SHRINK / scale.y),
		maxf(0.0, size.z * 0.5 - SHRINK / scale.z))
	var first := vertices.size()
	for corner in 8:
		vertices.append(pose * Vector3(
			half.x if corner & 1 else -half.x,
			half.y if corner & 2 else -half.y,
			half.z if corner & 4 else -half.z))
	for index in FACES:
		indices.append(first + index)
