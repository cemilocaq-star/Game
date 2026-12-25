extends RefCounted
## The Energy Core: the Bomb Rush objective prop. A completely fictional cartoon gadget (a chunky hazard-yellow
## battery brick with a rubber carry bar, steel corner posts, a seven-segment timer, three status LEDs and a blinking
## antenna). It has no real device parts and no working mechanism, only silhouette and colour.
##
## Everything is merged into ONE ArrayMesh with ONE ShaderMaterial (shaders/energy_core.gdshader). Per vertex:
##   COLOR.rgb base colour, COLOR.a roughness, UV = (emissive group, segment bit), UV2.x = metallic.
## So plastic (rough 0.35), rubber (0.9) and steel (metallic 0.8) react differently to light without extra materials.
##
## Faces +Z (the screen). The origin is the centre of the base plate on the ground; it is about 0.9 m wide and 0.9 m
## tall with the antenna. Budget: <= 2000 triangles, 1 material (measured by tests/test_energy_core.gd).

const SHADER := preload("res://shaders/energy_core.gdshader")

const YELLOW := Color("#FFC21A")
const AMBER := Color("#E39A0B")
const STEEL := Color("#5E6978")
const DARK_STEEL := Color("#2A2F37")
const RUBBER := Color("#15171A")
const BEZEL := Color("#101318")
const SCREEN_BACK := Color("#07191A")
const SEGMENT_OFF := Color("#2E2412")
const LED_RED := Color("#5C1510")
const LED_GREEN := Color("#12501C")
const LED_BLUE := Color("#14305E")

const PLASTIC := 0.35
const RUBBER_ROUGH := 0.92
const STEEL_ROUGH := 0.42

## Emissive groups read by the shader.
const GROUP_NONE := 0.0
const GROUP_RED := 1.0
const GROUP_GREEN := 2.0
const GROUP_BLUE := 3.0
const GROUP_SCREEN := 4.0
const GROUP_SEGMENT := 5.0

## Seven-segment cell layout (digit centre offsets and sizes, metres). Bit order a b c d e f g.
const DIGIT_CENTERS := [-0.10, 0.10]
const SCREEN_Y := 0.30
const SCREEN_Z := 0.309
const SEG_THICK := 0.02
const SEG_H_LEN := 0.085
const SEG_V_LEN := 0.062


static func _blank() -> Dictionary:
	return {"positions": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(),
		"uvs": PackedVector2Array(), "uv2s": PackedVector2Array()}


## Godot's front faces are CLOCKWISE: for a triangle a, b, c that faces the viewer, (b - a) x (c - a) points AWAY from the
## viewer (measured on BoxMesh: all 12 triangles). The outward flat normal is therefore the negated cross product.
static func _push(into: Dictionary, a: Vector3, b: Vector3, c: Vector3, color: Color, rough: float, metal: float, group: float, bit: float) -> void:
	var normal := -(b - a).cross(c - a)
	if normal.length_squared() < 0.0000001:
		return
	normal = normal.normalized()
	var tint := Color(color.r, color.g, color.b, rough)
	for vertex in [a, b, c]:
		into.positions.append(vertex)
		into.normals.append(normal)
		into.colors.append(tint)
		into.uvs.append(Vector2(group, bit))
		into.uv2s.append(Vector2(metal, 0.0))


## Appends a PrimitiveMesh, transformed, flat-shaded (one normal per triangle).
static func _part(into: Dictionary, mesh: PrimitiveMesh, xform: Transform3D, color: Color, rough: float, metal: float = 0.0, group: float = GROUP_NONE, bit: float = 0.0) -> void:
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0, indices.size(), 3):
		_push(into, xform * vertices[indices[i]], xform * vertices[indices[i + 1]], xform * vertices[indices[i + 2]], color, rough, metal, group, bit)


static func _box(into: Dictionary, size: Vector3, center: Vector3, color: Color, rough: float, metal: float = 0.0, group: float = GROUP_NONE, bit: float = 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_part(into, mesh, Transform3D(Basis.IDENTITY, center), color, rough, metal, group, bit)


static func _cylinder(into: Dictionary, radius: float, height: float, center: Vector3, color: Color, rough: float, metal: float = 0.0, sides: int = 8, basis: Basis = Basis.IDENTITY) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	_part(into, mesh, Transform3D(basis, center), color, rough, metal)


static func _sphere(into: Dictionary, radius: float, center: Vector3, color: Color, rough: float, group: float = GROUP_NONE) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	_part(into, mesh, Transform3D(Basis.IDENTITY, center), color, rough, 0.0, group)


## A flat rectangle facing +Z (the seven-segment cells and the screen backing).
static func _quad(into: Dictionary, center: Vector3, size: Vector2, color: Color, group: float, bit: float) -> void:
	var half := size * 0.5
	var a := center + Vector3(-half.x, -half.y, 0.0)
	var b := center + Vector3(half.x, -half.y, 0.0)
	var c := center + Vector3(half.x, half.y, 0.0)
	var d := center + Vector3(-half.x, half.y, 0.0)
	# Clockwise seen from +Z (the front), like the primitive meshes.
	_push(into, a, d, c, color, 0.3, 0.0, group, bit)
	_push(into, a, c, b, color, 0.3, 0.0, group, bit)


## Segment a..g of a digit centred at x: [offset from the digit centre, size].
static func segment_rect(segment: int) -> Array:
	match segment:
		0: return [Vector2(0.0, 0.065), Vector2(SEG_H_LEN, SEG_THICK)]
		1: return [Vector2(0.05, 0.0325), Vector2(SEG_THICK, SEG_V_LEN)]
		2: return [Vector2(0.05, -0.0325), Vector2(SEG_THICK, SEG_V_LEN)]
		3: return [Vector2(0.0, -0.065), Vector2(SEG_H_LEN, SEG_THICK)]
		4: return [Vector2(-0.05, -0.0325), Vector2(SEG_THICK, SEG_V_LEN)]
		5: return [Vector2(-0.05, 0.0325), Vector2(SEG_THICK, SEG_V_LEN)]
		_: return [Vector2(0.0, 0.0), Vector2(SEG_H_LEN, SEG_THICK)]


static func build() -> ArrayMesh:
	var m := _blank()
	# Base plate and rubber feet.
	_cylinder(m, 0.62, 0.05, Vector3(0.0, 0.025, 0.0), DARK_STEEL, STEEL_ROUGH, 0.6, 10)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(m, Vector3(0.13, 0.05, 0.13), Vector3(0.31 * sx, 0.075, 0.2 * sz), RUBBER, RUBBER_ROUGH)
	# Plastic body and the stepped lid.
	_box(m, Vector3(0.80, 0.34, 0.56), Vector3(0.0, 0.27, 0.0), YELLOW, PLASTIC)
	_box(m, Vector3(0.72, 0.07, 0.50), Vector3(0.0, 0.475, 0.0), AMBER, PLASTIC)
	# Steel corner posts and the two top rails.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(m, Vector3(0.09, 0.40, 0.09), Vector3(0.39 * sx, 0.28, 0.265 * sz), STEEL, STEEL_ROUGH, 0.8)
	for sz in [-1.0, 1.0]:
		_box(m, Vector3(0.80, 0.045, 0.045), Vector3(0.0, 0.50, 0.265 * sz), STEEL, STEEL_ROUGH, 0.8)
	# Hazard stripes on both flanks (black on the yellow body).
	for sx in [-1.0, 1.0]:
		for i in range(5):
			_box(m, Vector3(0.02, 0.15, 0.07), Vector3(0.405 * sx, 0.27, -0.20 + 0.10 * i), RUBBER, RUBBER_ROUGH)
	# Rubber carry bar: two posts, a crossbar and rounded ends.
	for sx in [-1.0, 1.0]:
		_cylinder(m, 0.035, 0.14, Vector3(0.24 * sx, 0.58, 0.0), RUBBER, RUBBER_ROUGH)
		_sphere(m, 0.05, Vector3(0.28 * sx, 0.665, 0.0), RUBBER, RUBBER_ROUGH)
	_cylinder(m, 0.04, 0.56, Vector3(0.0, 0.665, 0.0), RUBBER, RUBBER_ROUGH, 0.0, 8, Basis(Vector3(0, 0, 1), PI * 0.5))
	# Screen bezel, backing, two seven-segment digits and the three status LEDs.
	_box(m, Vector3(0.46, 0.22, 0.02), Vector3(0.0, SCREEN_Y, 0.295), BEZEL, 0.3)
	_quad(m, Vector3(0.0, SCREEN_Y, SCREEN_Z - 0.002), Vector2(0.40, 0.17), SCREEN_BACK, GROUP_SCREEN, 0.0)
	for digit in range(2):
		for segment in range(7):
			var rect := segment_rect(segment)
			var offset: Vector2 = rect[0]
			_quad(m, Vector3(float(DIGIT_CENTERS[digit]) + offset.x, SCREEN_Y + offset.y, SCREEN_Z), rect[1], SEGMENT_OFF, GROUP_SEGMENT, float(digit * 7 + segment))
	var led_colors := [LED_RED, LED_GREEN, LED_BLUE]
	var led_groups := [GROUP_RED, GROUP_GREEN, GROUP_BLUE]
	for i in range(3):
		_box(m, Vector3(0.07, 0.07, 0.035), Vector3(-0.13 + 0.13 * i, 0.15, 0.2975), led_colors[i], 0.25, 0.0, led_groups[i])
	# Back panel (the side nobody looks at first): vent slots, steel hinge plates, a rubber-capped port and a label plate.
	for i in range(4):
		_box(m, Vector3(0.52, 0.025, 0.02), Vector3(0.0, 0.17 + 0.055 * i, -0.285), RUBBER, RUBBER_ROUGH)
	for sx in [-1.0, 1.0]:
		_box(m, Vector3(0.12, 0.22, 0.03), Vector3(0.27 * sx, 0.27, -0.295), STEEL, STEEL_ROUGH, 0.8)
	_cylinder(m, 0.05, 0.05, Vector3(0.0, 0.13, -0.30), DARK_STEEL, STEEL_ROUGH, 0.6, 8, Basis(Vector3(1, 0, 0), PI * 0.5))
	_box(m, Vector3(0.22, 0.07, 0.012), Vector3(0.0, 0.40, -0.286), Color("#FFE9A6"), PLASTIC)
	# Blinking beacon on the lid and a tall antenna (the part that carries the silhouette at 40 m).
	_sphere(m, 0.06, Vector3(0.0, 0.54, -0.15), LED_RED, 0.25, GROUP_RED)
	_cylinder(m, 0.014, 0.30, Vector3(0.30, 0.66, -0.20), STEEL, STEEL_ROUGH, 0.8, 6)
	_sphere(m, 0.04, Vector3(0.30, 0.83, -0.20), LED_RED, 0.25, GROUP_RED)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = m.positions
	arrays[Mesh.ARRAY_NORMAL] = m.normals
	arrays[Mesh.ARRAY_COLOR] = m.colors
	arrays[Mesh.ARRAY_TEX_UV] = m.uvs
	arrays[Mesh.ARRAY_TEX_UV2] = m.uv2s
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material())
	mesh.custom_aabb = AABB(Vector3(-0.65, 0.0, -0.65), Vector3(1.3, 0.95, 1.3))
	return mesh


static func material() -> ShaderMaterial:
	var shader_material := ShaderMaterial.new()
	shader_material.shader = SHADER
	return shader_material


static func triangle_count(mesh: ArrayMesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		total += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total
