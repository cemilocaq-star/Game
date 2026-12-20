extends RefCounted
## Shared toolkit of the CITADEL DISTRICT builder: palette, the per-side mirroring state, materials and the
## primitive shapes (boxes, cylinders, ramps, walls, rooms). The model and zone files build on this.

const ZFIGHT_BIAS := preload("res://scripts/maps/citadel/zfight_bias.gd")
const SIZE := Vector2(160.0, 96.0)
## The map was widened from 120 m: everything that belongs to a team's outer half (keep, gate, wall-walk,
## the west houses) is authored for the old 120 m layout and pushed OUT metres towards its own wall. The new
## gap between the two halves is filled by zones/market_zone.gd.
const OUT := 20.0
## Auto mode (props and details): a piece authored at x <= CUT belongs to the outer half and is pushed out.
const CUT := -34.0
const WALL_H := 10.0
const WALK_Y := 5.0
const C_PAVE := Color("#A59B88")
const C_SAND := Color("#C9B58A")
const C_STONE := Color("#8D8A84")
const C_STONE_D := Color("#6B6963")
const C_MOSS := Color("#6E7F6A")
const C_WOOD := Color("#7A5230")
const C_WOOD_D := Color("#573823")
const C_PLASTER := Color("#CF9B74")
const C_OCHRE := Color("#D9B26B")
const C_TERRA := Color("#B5654A")
const C_SLATE := Color("#4F5663")
const C_IRON := Color("#3A3D44")
const C_CREAM := Color("#E4D9BC")
const C_BRICK := Color("#9C5A47")
const C_TEAL := Color("#5F8F8A")
const C_LEAF := Color("#4F8A49")
const C_WATER := Color("#3FA6B8")
const C_GLOW := Color("#FFD27A")
const STYLE := preload("res://scripts/maps/citadel_style.gd")
const HOUSE_COLORS := [Color("#CF9B74"), Color("#D9B26B"), Color("#C47E66"), Color("#B8A58C"), Color("#9FB0A0"), Color("#C9A27A")]

static var _root: Node3D
static var _full: bool = true
static var _s: float = 1.0
static var _shift: float = 0.0
static var _auto: bool = false
static var _tag: String = "C"
static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}
static var _shapes: Dictionary = {}
static var _glow: StandardMaterial3D


static func _side(sign_value: float, tag_value: String) -> void:
	_s = sign_value
	_tag = tag_value
	_plain()


## No outward push (the default for every zone, centre pieces and the market).
static func _plain() -> void:
	_shift = 0.0
	_auto = false


## Push everything built next out by OUT metres.
static func _outer() -> void:
	_shift = OUT
	_auto = false


## Push only the pieces authored at x <= CUT.
static func _by_x() -> void:
	_shift = 0.0
	_auto = true


static func _shift_at(x: float) -> float:
	if _auto:
		return OUT if x <= CUT else 0.0
	return _shift


static func _p(v: Vector3) -> Vector3:
	return Vector3((v.x - _shift_at(v.x)) * _s, v.y, v.z)


static func _accent() -> Color:
	return Color("#3F6FD6") if _s > 0.0 else Color("#D2483A")


static func _team_stone() -> Color:
	return Color("#7C8799") if _s > 0.0 else Color("#9A8179")


static func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	var material := _mats.get(key) as StandardMaterial3D
	if material == null:
		material = _new_material(color)
		_mats[key] = material
	return material


static func _new_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.76
	material.metallic = 0.04
	STYLE.texture_material(material, _surface_kind(color))
	return material


## Which pixel texture a palette colour (or a lightened/darkened variant of it) gets.
static func _surface_kind(color: Color) -> String:
	var table: Array = [
		[C_PAVE, "cobble"], [C_SAND, "ground"], [C_STONE, "stone"], [C_STONE_D, "stone"],
		[C_MOSS, "leaf"], [C_WOOD, "wood"], [C_WOOD_D, "wood"], [C_PLASTER, "plaster"],
		[C_OCHRE, "plaster"], [C_CREAM, "plaster"], [C_TEAL, "plaster"], [C_TERRA, "tile"],
		[C_SLATE, "tile"], [C_BRICK, "brick"], [C_LEAF, "leaf"],
		[Color("#8E8573"), "ground"], [Color("#7C8799"), "stone"], [Color("#9A8179"), "stone"], [Color("#8A8478"), "stone"],
		[HOUSE_COLORS[2], "plaster"], [HOUSE_COLORS[3], "plaster"], [HOUSE_COLORS[4], "plaster"]
	]
	var best := ""
	var best_distance := 0.1
	for entry: Array in table:
		var other: Color = entry[0]
		var distance := Vector3(color.r - other.r, color.g - other.g, color.b - other.b).length()
		if distance < best_distance:
			best_distance = distance
			best = entry[1]
	return best


static func _shape_for(size: Vector3) -> BoxShape3D:
	var shape := _shapes.get(size) as BoxShape3D
	if shape == null:
		shape = BoxShape3D.new()
		shape.size = size
		_shapes[size] = shape
	return shape


static func _mesh_for(size: Vector3) -> BoxMesh:
	var mesh := _meshes.get(size) as BoxMesh
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = size
		_meshes[size] = mesh
	return mesh


## Box at `pos` (authored for the blue half, mirrored by the current side). Non-solid boxes are
## decoration only and are skipped entirely in collision-only (server) mode.
static func _b(nm: String, size: Vector3, pos: Vector3, color: Color, solid: bool = true) -> Node3D:
	if not solid and not _full:
		return null
	var host: Node3D = StaticBody3D.new() if solid else Node3D.new()
	host.name = "%s_%s" % [nm, _tag]
	host.position = _p(pos)
	if solid:
		var collision := CollisionShape3D.new()
		collision.shape = _shape_for(size)
		host.add_child(collision)
	if _full:
		var instance := MeshInstance3D.new()
		instance.mesh = _mesh_for(size)
		instance.material_override = _mat(color)
		_separate_coplanar_faces(instance, host.name, size)
		host.add_child(instance)
	_root.add_child(host)
	return host


## Visual only: where this box shares a face plane with another box of a different colour (found by
## tools/map_audit/classify.py, listed in zfight_bias.gd) the face that belongs on top is drawn a few centimetres further out,
## so the two never flicker. The collision shape is not touched.
static func _separate_coplanar_faces(instance: MeshInstance3D, host_name: String, size: Vector3) -> void:
	var bias: Variant = ZFIGHT_BIAS.TABLE.get(host_name)
	if bias == null:
		return
	var low := Vector3(bias[0], bias[2], bias[4])
	var high := Vector3(bias[1], bias[3], bias[5])
	instance.position = (high - low) * 0.5
	instance.scale = Vector3.ONE + (high + low) / size


## Visual-only ring (a basin rim): outer radius `radius`, hole of `inner` metres radius, never solid.
static func _ring(nm: String, radius: float, inner: float, height: float, pos: Vector3, color: Color) -> Node3D:
	if not _full:
		return null
	var host := Node3D.new()
	host.name = "%s_%s" % [nm, _tag]
	host.position = _p(pos)
	var instance := MeshInstance3D.new()
	instance.mesh = STYLE.low_ring(inner / radius)
	instance.scale = Vector3(radius, height, radius)
	instance.material_override = _mat(color)
	host.add_child(instance)
	_root.add_child(host)
	return host


static func _cyl(nm: String, radius: float, height: float, pos: Vector3, color: Color, solid: bool = true) -> Node3D:
	if not solid and not _full:
		return null
	var host: Node3D = StaticBody3D.new() if solid else Node3D.new()
	host.name = "%s_%s" % [nm, _tag]
	host.position = _p(pos)
	if solid:
		var collision := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		collision.shape = shape
		host.add_child(collision)
	if _full:
		var instance := MeshInstance3D.new()
		instance.mesh = STYLE.low_cylinder()
		instance.scale = Vector3(radius, height, radius)
		instance.material_override = _mat(color)
		host.add_child(instance)
	_root.add_child(host)
	return host


static func _blob(nm: String, scale_value: Vector3, pos: Vector3, color: Color) -> void:
	if not _full:
		return
	var instance := MeshInstance3D.new()
	instance.name = "%s_%s" % [nm, _tag]
	instance.mesh = STYLE.low_sphere()
	instance.scale = scale_value
	instance.position = _p(pos)
	instance.material_override = _mat(color)
	_root.add_child(instance)


## Straight ramp from `bottom` up to `top`; a thick slab makes a solid wedge.
static func _ramp(nm: String, bottom: Vector3, top: Vector3, width: float, thick: float, color: Color) -> void:
	var push := _shift_at((bottom.x + top.x) * 0.5)
	var b := Vector3((bottom.x - push) * _s, bottom.y, bottom.z)
	var t := Vector3((top.x - push) * _s, top.y, top.z)
	var direction := t - b
	var x_axis := direction.normalized()
	var z_axis := x_axis.cross(Vector3.UP).normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	var size := Vector3(direction.length(), thick, width)
	var host := StaticBody3D.new()
	host.name = "%s_%s" % [nm, _tag]
	host.position = (b + t) * 0.5 - y_axis * thick * 0.5
	host.basis = Basis(x_axis, y_axis, z_axis)
	var collision := CollisionShape3D.new()
	collision.shape = _shape_for(size)
	host.add_child(collision)
	if _full:
		var instance := MeshInstance3D.new()
		instance.mesh = _mesh_for(size)
		instance.material_override = _mat(color)
		host.add_child(instance)
	_root.add_child(host)


## Solid staircase; `base` is the centre of the bottom edge at the starting height, `dir` an axis
## unit vector (authored for the blue half). Each step is a solid block down to base.y.
static func _steps(nm: String, base: Vector3, dir: Vector3, count: int, rise: float, tread: float, width: float, color: Color) -> void:
	for i in range(count):
		var h := float(i + 1) * rise
		var centre := base + dir * (tread * (float(i) + 0.5)) + Vector3(0.0, h * 0.5, 0.0)
		var size := Vector3(tread, h, width) if absf(dir.x) > 0.5 else Vector3(width, h, tread)
		_b("%s%d" % [nm, i], size, centre, color)


static func _wall_seg(nm: String, along_x: bool, fixed: float, a0: float, a1: float, thick: float, y0: float, h: float, color: Color) -> void:
	var length := a1 - a0
	var mid := (a0 + a1) * 0.5
	if along_x:
		_b(nm, Vector3(length, h, thick), Vector3(mid, y0 + h * 0.5, fixed), color)
	else:
		_b(nm, Vector3(thick, h, length), Vector3(fixed, y0 + h * 0.5, mid), color)


## Wall running along X (fixed z) or Z (fixed x) from a0 to a1. `doors` holds Vector3(centre, width,
## door_height); openings are sorted ascending along the wall and get lintels above them.
static func _wall(nm: String, along_x: bool, fixed: float, a0: float, a1: float, thick: float, y0: float, h: float, color: Color, doors: Array = []) -> void:
	var cursor := a0
	var index := 0
	for door in doors:
		var d := door as Vector3
		var d0 := d.x - d.y * 0.5
		var d1 := d.x + d.y * 0.5
		if d0 > cursor + 0.01:
			_wall_seg("%sSeg%d" % [nm, index], along_x, fixed, cursor, d0, thick, y0, h, color)
		if h > d.z + 0.01:
			_wall_seg("%sLintel%d" % [nm, index], along_x, fixed, d0, d1, thick, y0 + d.z, h - d.z, color)
		cursor = d1
		index += 1
	if a1 > cursor + 0.01:
		_wall_seg("%sEnd" % nm, along_x, fixed, cursor, a1, thick, y0, h, color)


## Four walls of a room (wall centres on the rectangle edges). Door arrays: Vector3(centre, width, height).
static func _room(nm: String, x0: float, x1: float, z0: float, z1: float, h: float, thick: float, color: Color, dn: Array = [], ds: Array = [], dw: Array = [], de: Array = []) -> void:
	var e := thick * 0.5
	_wall(nm + "N", true, z0, x0 - e, x1 + e, thick, 0.0, h, color, dn)
	_wall(nm + "S", true, z1, x0 - e, x1 + e, thick, 0.0, h, color, ds)
	_wall(nm + "W", false, x0, z0 + e, z1 - e, thick, 0.0, h, color, dw)
	_wall(nm + "E", false, x1, z0 + e, z1 - e, thick, 0.0, h, color, de)


## Gabled roof (a triangular prism whose ridge runs along z).
static func _prism(nm: String, size: Vector3, pos: Vector3, color: Color) -> void:
	if not _full:
		return
	var host := Node3D.new()
	host.name = "%s_%s" % [nm, _tag]
	host.position = _p(pos)
	var instance := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.material_override = _mat(color)
	host.add_child(instance)
	_root.add_child(host)


## A glowing box (lanterns, torches).
static func _glow_box(nm: String, size: Vector3, pos: Vector3) -> void:
	if not _full:
		return
	var host := _b(nm, size, pos, C_GLOW, false)
	if host == null:
		return
	if _glow == null:
		_glow = _new_material(C_GLOW)
		_glow.emission_enabled = true
		_glow.emission = C_GLOW
		_glow.emission_energy_multiplier = 1.4
	(host.get_child(0) as MeshInstance3D).material_override = _glow
