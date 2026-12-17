extends RefCounted
## Merges the static, opaque map geometry into one mesh per surface look and map cell, so a street of boxes,
## barrels and trees costs one draw call instead of hundreds. The colour of each piece moves into the vertex
## colours, which lets every piece that shares a texture, finish and shadow setting share one material.
## Cells keep frustum culling useful; pieces too long for a cell go into their own "wide" bucket so they do not
## stretch a cell's bounds. Physics bodies and their host nodes stay; only the drawn MeshInstance3D is replaced.
## Invisible, scripted, transparent or object-space textured nodes are left alone. Normal-mapped pieces are merged only when
## their texture is world triplanar; the merged mesh then carries tangents that follow the triplanar projection axes.

const CELL := 48.0
const WIDE := 40.0
const PREFIX := "StaticBatch_"
const META := &"static_batch"


static func merge_static(root: Node3D) -> Dictionary:
	var groups: Dictionary = {}
	var sources: Array[MeshInstance3D] = []
	var arrays: Dictionary = {}
	_collect(root, Transform3D.IDENTITY, groups, sources, arrays)
	var materials: Dictionary = {}
	var batches := 0
	for key: String in groups:
		var group: Dictionary = groups[key]
		var source: MeshInstance3D = group.entries[0].node
		var look: String = group.look
		var material := materials.get(look) as StandardMaterial3D
		if material == null:
			material = (source.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			material.albedo_color = Color.WHITE
			material.vertex_color_use_as_albedo = true
			material.vertex_color_is_srgb = true
			materials[look] = material
		var instance := MeshInstance3D.new()
		instance.name = "%s%d" % [PREFIX, batches]
		instance.mesh = _merge(group.entries, arrays)
		instance.material_override = material
		instance.layers = source.layers
		instance.cast_shadow = source.cast_shadow
		instance.set_meta(META, true)
		root.add_child(instance)
		batches += 1
	for node in sources:
		node.get_parent().remove_child(node)
		node.free()
	return {"batches": batches, "merged": sources.size(), "materials": materials.size(), "draws_saved": sources.size() - batches}


static func _collect(node: Node, transform: Transform3D, groups: Dictionary, sources: Array[MeshInstance3D], arrays: Dictionary) -> void:
	for child in node.get_children():
		var spatial := child as Node3D
		# A hidden node hides its whole branch, and a scripted one may move or repaint what is under it.
		if spatial == null or not spatial.visible or spatial.get_script() != null or spatial.has_meta(META):
			continue
		var next := transform * spatial.transform
		var mesh_node := spatial as MeshInstance3D
		if mesh_node != null and mesh_node.get_child_count() == 0 and _mergeable(mesh_node, arrays):
			var look := _look(mesh_node)
			var bounds := next * mesh_node.mesh.get_aabb()
			var cell := "wide"
			if maxf(bounds.size.x, bounds.size.z) <= WIDE:
				var centre := bounds.get_center()
				cell = "%d,%d" % [floori(centre.x / CELL), floori(centre.z / CELL)]
			var key := look + "|" + cell
			if not groups.has(key):
				groups[key] = {"look": look, "entries": []}
			groups[key].entries.append({"node": mesh_node, "transform": next})
			sources.append(mesh_node)
			continue
		_collect(spatial, next, groups, sources, arrays)


static func _mergeable(node: MeshInstance3D, arrays: Dictionary) -> bool:
	var material := node.material_override as StandardMaterial3D
	if node.mesh == null or material == null or node.mesh.get_surface_count() != 1:
		return false
	if material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or material.next_pass != null:
		return false
	if material.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or material.vertex_color_use_as_albedo:
		return false
	if material.albedo_texture != null and not (material.uv1_triplanar and material.uv1_world_triplanar):
		return false
	if material.normal_enabled and not (material.normal_texture != null and material.uv1_triplanar and material.uv1_world_triplanar):
		return false
	if not arrays.has(node.mesh):
		var data: Array = node.mesh.surface_get_arrays(0)
		arrays[node.mesh] = data if data.size() == Mesh.ARRAY_MAX and data[Mesh.ARRAY_VERTEX] != null and data[Mesh.ARRAY_NORMAL] != null else []
	return not (arrays[node.mesh] as Array).is_empty()


## Everything that must match for two pieces to be drawn in one call; their colour is not part of it.
static func _look(node: MeshInstance3D) -> String:
	var m := node.material_override as StandardMaterial3D
	return str([
		m.albedo_texture.get_instance_id() if m.albedo_texture != null else 0, m.uv1_scale, m.uv1_offset,
		m.uv1_triplanar_sharpness, m.texture_filter, m.roughness, m.metallic, m.metallic_specular,
		m.emission_enabled, m.emission, m.emission_energy_multiplier, m.cull_mode, m.shading_mode,
		m.normal_enabled, m.normal_texture.get_instance_id() if m.normal_texture != null else 0, m.normal_scale,
		node.layers, node.cast_shadow,
	])


## One mesh in the root's space out of the entries' meshes. World triplanar textures need no UVs.
static func _merge(entries: Array, arrays: Dictionary) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var tangents := PackedFloat32Array()
	var with_tangents := (entries[0].node.material_override as StandardMaterial3D).normal_enabled
	for entry: Dictionary in entries:
		var node: MeshInstance3D = entry.node
		var pose: Transform3D = entry.transform
		var data: Array = arrays[node.mesh]
		var source_vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var first := vertices.size()
		var count := source_vertices.size()
		vertices.append_array(pose * source_vertices)
		# Stretched pieces need the inverse transpose to keep their normals square to their faces.
		var normal_basis := pose.basis.inverse().transposed()
		for normal: Vector3 in data[Mesh.ARRAY_NORMAL]:
			var world_normal := (normal_basis * normal).normalized()
			normals.append(world_normal)
			if with_tangents:
				tangents.append_array(triplanar_tangent(world_normal))
		var tint := PackedColorArray()
		tint.resize(count)
		tint.fill((node.material_override as StandardMaterial3D).albedo_color)
		colors.append_array(tint)
		var source_indices := PackedInt32Array()
		if data[Mesh.ARRAY_INDEX] != null:
			source_indices = data[Mesh.ARRAY_INDEX]
		if source_indices.is_empty():
			source_indices.resize(count)
			for i in count:
				source_indices[i] = i
		var mirrored := pose.basis.determinant() < 0.0
		for i in range(0, source_indices.size(), 3):
			indices.append(first + source_indices[i])
			indices.append(first + source_indices[i + (2 if mirrored else 1)])
			indices.append(first + source_indices[i + (1 if mirrored else 2)])
	var output: Array = []
	output.resize(Mesh.ARRAY_MAX)
	output[Mesh.ARRAY_VERTEX] = vertices
	output[Mesh.ARRAY_NORMAL] = normals
	output[Mesh.ARRAY_COLOR] = colors
	output[Mesh.ARRAY_INDEX] = indices
	if with_tangents:
		output[Mesh.ARRAY_TANGENT] = tangents
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, output)
	return mesh


## Tangent (xyz) and handedness (w) that line a tangent-space normal map up with Godot's world triplanar projection:
## the dominant axis of the normal picks the plane, u runs along +X (Y and Z planes) or -Z (X plane), and the
## normal map's up direction is -Z, +Y, +Y respectively. w is the sign of the dominant normal component.
static func triplanar_tangent(normal: Vector3) -> Array:
	var a := normal.abs()
	if a.x >= a.y and a.x >= a.z:
		return [0.0, 0.0, -1.0, 1.0 if normal.x >= 0.0 else -1.0]
	if a.y >= a.z:
		return [1.0, 0.0, 0.0, 1.0 if normal.y >= 0.0 else -1.0]
	return [1.0, 0.0, 0.0, 1.0 if normal.z >= 0.0 else -1.0]
