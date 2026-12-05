extends SceneTree
## Prints a hash of everything the Citadel builder creates (names, types, transforms, sizes, colours), for the
## full and the collision-only build. A refactor of the builder must leave both hashes unchanged.
## godot --headless --path . --script tools/qa/citadel_fingerprint.gd

const CITADEL := preload("res://scripts/maps/map_citadel.gd")


func _initialize() -> void:
	call_deferred("_run")


func _describe(node: Node, lines: PackedStringArray, depth: int) -> void:
	var line := "%d|%s|%s" % [depth, node.name, node.get_class()]
	if node is Node3D:
		var t: Transform3D = node.transform
		line += "|%s|%s" % [str(t.origin.snapped(Vector3.ONE * 0.0001)), str(t.basis.get_euler().snapped(Vector3.ONE * 0.0001))]
	if node is MeshInstance3D and node.mesh != null:
		line += "|" + node.mesh.get_class()
		if node.mesh is BoxMesh:
			line += str(node.mesh.size.snapped(Vector3.ONE * 0.0001))
		elif node.mesh is CylinderMesh:
			line += "%s/%s/%s" % [node.mesh.top_radius, node.mesh.bottom_radius, node.mesh.height]
		var material: Material = node.get_surface_override_material(0)
		if material == null:
			material = node.mesh.surface_get_material(0) if node.mesh.get_surface_count() > 0 else null
		if material is StandardMaterial3D:
			line += "|" + material.albedo_color.to_html()
	if node is CollisionShape3D and node.shape is BoxShape3D:
		line += str(node.shape.size.snapped(Vector3.ONE * 0.0001))
	if node is CollisionShape3D and node.shape is CylinderShape3D:
		line += "%s/%s" % [node.shape.radius, node.shape.height]
	lines.append(line)
	for child in node.get_children():
		_describe(child, lines, depth + 1)


func _run() -> void:
	for full in [true, false]:
		var holder := Node3D.new()
		root.add_child(holder)
		CITADEL.build(holder, full)
		var lines := PackedStringArray()
		_describe(holder, lines, 0)
		var text := "\n".join(lines)
		print("FINGERPRINT full=%s nodes=%d sha256=%s" % [str(full), lines.size(), text.sha256_text()])
		holder.queue_free()
		await process_frame
	quit(0)
