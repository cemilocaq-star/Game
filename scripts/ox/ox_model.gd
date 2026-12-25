extends RefCounted
## The OxenWar ox, built from a handful of primitives and merged into one flat-shaded mesh with vertex colours (the
## same chunky low-poly look as the Citadel's boxes and blobs): body, hump, head, horns, ears, nose ring and a
## team-coloured saddle cloth are ONE draw call, each leg is its own small mesh so it can swing. A herd of five is
## about 25 draw calls. Also builds a flat heraldic ox-head plaque (the crest) for banners and flags.
##
## Facing: the ox looks along -Z (Godot's forward). Height of the back 1.7 m, length about 2.9 m.

const BONE := Color("#E9DDB8")
const HOOF := Color("#2B2622")
const BRASS := Color("#D9A93A")
const EYE := Color("#151210")
const COATS := [Color("#6B4A32"), Color("#8A5A38"), Color("#DCCDB0"), Color("#3F3A36"), Color("#A5784A")]
const LEG_NAMES := ["LegFL", "LegFR", "LegBL", "LegBR"]


## Appends `mesh` (a PrimitiveMesh) to the flat arrays, transformed, one flat colour, one normal per triangle.
static func _part(into: Dictionary, mesh: PrimitiveMesh, xform: Transform3D, color: Color) -> void:
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var positions: PackedVector3Array = into.positions
	var normals: PackedVector3Array = into.normals
	var colors: PackedColorArray = into.colors
	for i in range(0, indices.size(), 3):
		var a: Vector3 = xform * vertices[indices[i]]
		var b: Vector3 = xform * vertices[indices[i + 1]]
		var c: Vector3 = xform * vertices[indices[i + 2]]
		var normal := (b - a).cross(c - a)
		if normal.length_squared() < 0.0000001:
			continue
		normal = normal.normalized()
		for vertex in [a, b, c]:
			positions.append(vertex)
			normals.append(normal)
			colors.append(color)
	into.positions = positions
	into.normals = normals
	into.colors = colors


static func _blank() -> Dictionary:
	return {"positions": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray()}


static func _commit(parts: Dictionary, material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = parts.positions
	arrays[Mesh.ARRAY_NORMAL] = parts.normals
	arrays[Mesh.ARRAY_COLOR] = parts.colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	m.metallic_specular = 0.2
	return m


static func _sphere(radius_x: float, radius_y: float, radius_z: float, at: Vector3, rings: int = 5, segments: int = 9) -> Array:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = segments
	mesh.rings = rings
	var t := Transform3D(Basis.from_scale(Vector3(radius_x, radius_y, radius_z)), at)
	return [mesh, t]


static func _box(size: Vector3, at: Vector3, tilt: Vector3 = Vector3.ZERO) -> Array:
	var mesh := BoxMesh.new()
	mesh.size = size
	return [mesh, Transform3D(Basis.from_euler(tilt), at)]


## A tapered tube from `a` (radius ra) to `b` (radius rb).
static func _tube(a: Vector3, b: Vector3, ra: float, rb: float, segments: int = 6) -> Array:
	var mesh := CylinderMesh.new()
	mesh.top_radius = rb
	mesh.bottom_radius = ra
	mesh.height = a.distance_to(b)
	mesh.radial_segments = segments
	mesh.rings = 1
	mesh.cap_top = true
	mesh.cap_bottom = true
	var up := (b - a).normalized()
	# Turn the cylinder's axis (local +Y) to point from a to b (b has the top radius).
	var basis := Basis.IDENTITY
	if up.dot(Vector3.UP) < -0.9999:
		basis = Basis(Vector3.RIGHT, PI)
	elif up.dot(Vector3.UP) < 0.9999:
		basis = Basis(Quaternion(Vector3.UP, up))
	return [mesh, Transform3D(basis, (a + b) * 0.5)]


static func _add(into: Dictionary, shape: Array, color: Color) -> void:
	_part(into, shape[0], shape[1], color)


## A curved horn as four tapering segments. `side` is -1 (left) or +1 (right).
static func _horn(into: Dictionary, side: float, root: Vector3, scale: float = 1.0) -> void:
	var points := [
		root,
		root + Vector3(side * 0.20, 0.04, 0.0) * scale,
		root + Vector3(side * 0.36, 0.16, -0.05) * scale,
		root + Vector3(side * 0.42, 0.34, -0.14) * scale,
		root + Vector3(side * 0.38, 0.50, -0.26) * scale,
	]
	var radii := [0.085, 0.07, 0.052, 0.036, 0.012]
	for i in range(4):
		_add(into, _tube(points[i], points[i + 1], radii[i] * scale, radii[i + 1] * scale), BONE)


## coat: body colour. accent: saddle cloth (team colour, or gold for a neutral herd).
static func build(coat: Color = COATS[0], accent: Color = BRASS) -> Node3D:
	var root := Node3D.new()
	root.name = "Ox"
	var light := coat.lightened(0.28)
	var dark := coat.darkened(0.3)
	var body := _blank()
	_add(body, _sphere(0.56, 0.58, 1.0, Vector3(0, 1.06, -0.05)), coat)           # barrel
	_add(body, _sphere(0.52, 0.50, 0.55, Vector3(0, 1.10, 0.62)), coat)             # rump
	_add(body, _sphere(0.46, 0.42, 0.52, Vector3(0, 1.48, -0.52)), dark)            # shoulder hump
	_add(body, _sphere(0.36, 0.36, 0.46, Vector3(0, 1.17, -1.22)), coat)            # head
	_add(body, _sphere(0.27, 0.22, 0.26, Vector3(0, 1.04, -1.56), 4, 8), light)     # muzzle
	_add(body, _sphere(0.30, 0.30, 0.32, Vector3(0, 1.28, -0.95), 4, 8), dark)       # brow / poll
	_add(body, _box(Vector3(0.10, 0.18, 0.22), Vector3(-0.37, 1.27, -1.02), Vector3(0, 0, 0.5)), dark)   # ears
	_add(body, _box(Vector3(0.10, 0.18, 0.22), Vector3(0.37, 1.27, -1.02), Vector3(0, 0, -0.5)), dark)
	_add(body, _sphere(0.055, 0.055, 0.055, Vector3(-0.21, 1.26, -1.46), 3, 5), EYE)
	_add(body, _sphere(0.055, 0.055, 0.055, Vector3(0.21, 1.26, -1.46), 3, 5), EYE)
	_add(body, _sphere(0.04, 0.05, 0.03, Vector3(-0.09, 1.03, -1.81), 3, 5), EYE)    # nostrils
	_add(body, _sphere(0.04, 0.05, 0.03, Vector3(0.09, 1.03, -1.81), 3, 5), EYE)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.075
	ring.outer_radius = 0.115
	ring.rings = 8
	ring.ring_segments = 5
	_part(body, ring, Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0, 0)), Vector3(0, 0.90, -1.80)), BRASS)   # nose ring
	_horn(body, -1.0, Vector3(-0.27, 1.40, -1.10))
	_horn(body, 1.0, Vector3(0.27, 1.40, -1.10))
	_add(body, _box(Vector3(0.78, 0.07, 0.80), Vector3(0, 1.66, 0.12), Vector3(0.0, 0.0, 0.0)), accent)       # saddle cloth
	_add(body, _box(Vector3(0.84, 0.30, 0.07), Vector3(0, 1.50, 0.52)), accent.darkened(0.15))
	var body_node := MeshInstance3D.new()
	body_node.name = "Body"
	body_node.mesh = _commit(body, material())
	root.add_child(body_node)
	var legs: Array[Node3D] = []
	var hips := [Vector3(-0.30, 0.86, -0.62), Vector3(0.30, 0.86, -0.62), Vector3(-0.30, 0.86, 0.72), Vector3(0.30, 0.86, 0.72)]
	for i in range(4):
		var leg := Node3D.new()
		leg.name = LEG_NAMES[i]
		leg.position = hips[i]
		var parts := _blank()
		_add(parts, _tube(Vector3(0, 0.05, 0), Vector3(0, -0.62, 0), 0.14, 0.095), dark)
		_add(parts, _box(Vector3(0.20, 0.14, 0.26), Vector3(0, -0.78, -0.02)), HOOF)
		var mesh_node := MeshInstance3D.new()
		mesh_node.mesh = _commit(parts, material())
		leg.add_child(mesh_node)
		root.add_child(leg)
		legs.append(leg)
	var tail := Node3D.new()
	tail.name = "Tail"
	tail.position = Vector3(0, 1.38, 1.12)
	var tail_parts := _blank()
	_add(tail_parts, _tube(Vector3.ZERO, Vector3(0, -0.5, 0.12), 0.05, 0.035), dark)
	_add(tail_parts, _sphere(0.09, 0.16, 0.09, Vector3(0, -0.62, 0.14), 3, 6), HOOF)
	var tail_mesh := MeshInstance3D.new()
	tail_mesh.mesh = _commit(tail_parts, material())
	tail.add_child(tail_mesh)
	root.add_child(tail)
	root.set_meta("legs", legs)
	root.set_meta("body", body_node)
	root.set_meta("tail", tail)
	return root


## One gallop step. `phase` in radians (advance it by speed / stride), `intensity` 0 (standing) .. 1 (full gallop).
static func animate(ox: Node3D, phase: float, intensity: float) -> void:
	var legs: Array = ox.get_meta("legs", [])
	if legs.size() != 4:
		return
	var swing := 0.85 * intensity
	# Bounding gait: the front pair strikes together, the rear pair a beat later.
	legs[0].rotation.x = sin(phase) * swing
	legs[1].rotation.x = sin(phase + 0.25) * swing
	legs[2].rotation.x = sin(phase + 2.3) * swing
	legs[3].rotation.x = sin(phase + 2.55) * swing
	var body: Node3D = ox.get_meta("body")
	body.position.y = absf(sin(phase + 0.6)) * 0.12 * intensity
	body.rotation.x = sin(phase + 0.4) * 0.07 * intensity
	var tail: Node3D = ox.get_meta("tail")
	tail.rotation.x = 0.5 + sin(phase * 1.5) * 0.3 * intensity


## Flat heraldic crest: a front view of the ox head (face, horns, ears, muzzle, nose ring) on a round field. Faces +Z,
## about `size` metres wide. field: the shield colour, ink: the head colour.
static func crest(size: float = 1.0, field: Color = Color("#1E3C5A"), ink: Color = Color("#E9DDB8")) -> MeshInstance3D:
	var parts := _blank()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.5
	disc.height = 0.04
	disc.radial_segments = 14
	disc.rings = 1
	var face := Basis.from_euler(Vector3(PI * 0.5, 0, 0))
	_part(parts, disc, Transform3D(face, Vector3(0, 0, 0)), field)
	var rim := CylinderMesh.new()
	rim.top_radius = 0.5
	rim.bottom_radius = 0.5
	rim.height = 0.03
	rim.radial_segments = 14
	rim.rings = 1
	_part(parts, rim, Transform3D(face, Vector3(0, 0, -0.012)), BRASS)
	var z := 0.03
	_add(parts, _sphere(0.17, 0.2, 0.03, Vector3(0, 0.02, z)), ink)                          # forehead and face
	_add(parts, _sphere(0.12, 0.09, 0.035, Vector3(0, -0.17, z + 0.01), 4, 8), ink.darkened(0.12))   # muzzle
	_add(parts, _sphere(0.02, 0.025, 0.02, Vector3(-0.045, -0.17, z + 0.04), 3, 5), EYE)
	_add(parts, _sphere(0.02, 0.025, 0.02, Vector3(0.045, -0.17, z + 0.04), 3, 5), EYE)
	_add(parts, _sphere(0.025, 0.025, 0.02, Vector3(-0.075, 0.07, z + 0.03), 3, 5), EYE)
	_add(parts, _sphere(0.025, 0.025, 0.02, Vector3(0.075, 0.07, z + 0.03), 3, 5), EYE)
	for side in [-1.0, 1.0]:
		var pts := [Vector3(side * 0.13, 0.16, z), Vector3(side * 0.24, 0.17, z), Vector3(side * 0.33, 0.24, z), Vector3(side * 0.36, 0.34, z), Vector3(side * 0.31, 0.42, z)]
		var radii := [0.045, 0.04, 0.032, 0.022, 0.008]
		for i in range(4):
			_add(parts, _tube(pts[i], pts[i + 1], radii[i], radii[i + 1], 5), ink)
		_add(parts, _box(Vector3(0.12, 0.05, 0.03), Vector3(side * 0.22, 0.06, z - 0.005), Vector3(0, 0, side * -0.4)), ink.darkened(0.2))   # ear
	var ring := TorusMesh.new()
	ring.inner_radius = 0.025
	ring.outer_radius = 0.045
	ring.rings = 8
	ring.ring_segments = 4
	_part(parts, ring, Transform3D(Basis.IDENTITY, Vector3(0, -0.25, z + 0.02)), BRASS)
	var node := MeshInstance3D.new()
	node.name = "OxCrest"
	node.mesh = _commit(parts, material())
	node.scale = Vector3.ONE * size
	return node
