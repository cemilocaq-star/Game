class_name MapWorldBuilder
extends RefCounted
## Builds the arena. OxenWar now ships one large map, CITADEL DISTRICT (scripts/maps/map_citadel.gd);
## the map_index parameters are kept so rooms, menus and the network protocol stay compatible.

const CITADEL := preload("res://scripts/maps/map_citadel.gd")


## Energy sites of the demolition mode (floor level, pad centre).
static func objective_site(_map_index: int, site_id: String) -> Vector3:
	return CITADEL.objective_site(site_id)


static func in_swim_zone(_map_index: int, position: Vector3) -> bool:
	return CITADEL.in_swim_zone(position)


static func build(parent: Node3D, map_index: int, include_landmarks: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "GeneratedWorld_%d" % map_index
	parent.add_child(root)
	CITADEL.build(root, include_landmarks)
	_build_objective_sites(root, map_index)
	return root


static func _build_objective_sites(root: Node3D, map_index: int) -> void:
	var site_data := [
		{"id": "A", "position": objective_site(map_index, "A"), "color": Color("#FF9B62")},
		{"id": "B", "position": objective_site(map_index, "B"), "color": Color("#65DFFF")}
	]
	for site in site_data:
		var site_id := str(site.id)
		var site_position: Vector3 = site.position
		var tint: Color = site.color
		_box(root, "ObjectiveSite_%s_Pad" % site_id, Vector3(5.0, 0.22, 5.0), site_position + Vector3(0.0, 0.11, 0.0), tint.darkened(0.62))
		var ring := MeshInstance3D.new()
		ring.name = "ObjectiveSite_%s_EnergyRing" % site_id
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 1.72
		ring_mesh.outer_radius = 1.9
		# A thin ring seen from the ground: the default 64 x 32 segments were 4096 triangles.
		ring_mesh.rings = 32
		ring_mesh.ring_segments = 6
		ring.mesh = ring_mesh
		ring.position = site_position + Vector3(0.0, 0.28, 0.0)
		var ring_material := _material(tint)
		ring_material.emission_enabled = true
		ring_material.emission = tint
		ring_material.emission_energy_multiplier = 1.35
		ring.material_override = ring_material
		root.add_child(ring)
		_cylinder(root, "ObjectiveSite_%s_Beacon" % site_id, 0.16, 2.4, site_position + Vector3(0.0, 1.2, 0.0), tint, false)
		_label(root, "ENERGY SITE " + site_id, site_position + Vector3(0.0, 2.65, 0.0), tint.lightened(0.25))


static func _box(parent: Node3D, node_name: String, size: Vector3, position: Vector3, color: Color, solid: bool = true) -> Node3D:
	var host: Node3D = StaticBody3D.new() if solid else Node3D.new()
	host.name = node_name
	host.position = position
	if solid:
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		host.add_child(collision)
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.material_override = _material(color)
	host.add_child(instance)
	parent.add_child(host)
	return host


static func _cylinder(parent: Node3D, node_name: String, radius: float, height: float, position: Vector3, color: Color, solid: bool = true) -> Node3D:
	var host: Node3D = StaticBody3D.new() if solid else Node3D.new()
	host.name = node_name
	host.position = position
	if solid:
		var collision := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		collision.shape = shape
		host.add_child(collision)
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.84
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	instance.mesh = mesh
	instance.material_override = _material(color)
	host.add_child(instance)
	parent.add_child(host)
	return host


static func _label(parent: Node3D, text_value: String, position: Vector3, color: Color) -> void:
	var label := Label3D.new()
	label.text = text_value
	label.position = position
	label.font_size = 30
	label.outline_size = 8
	label.pixel_size = 0.008
	label.modulate = color
	parent.add_child(label)


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.76
	material.metallic = 0.04
	return material
