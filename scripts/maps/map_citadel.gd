extends RefCounted
## CITADEL DISTRICT - a large walled industrial-medieval town (120 x 96 m).
## Blue keep at -X, red keep at +X. Everything is authored for the blue (-X) half and mirrored in X
## (x -> -x), so both teams get identical ground. Centre pieces are symmetric and built once.
## Lanes: main avenue (z 0), north canal street + sunken canal bed (sewer route, z -40),
## south alley district with balconies (z 26..48), mid underpass tunnels through the south blocks.
## Elevations: wall-walks / keep roofs y=5 (ramps <= 27 deg), balconies y=3.2, bell tower y=6.5.

const SIZE := Vector2(120.0, 96.0)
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
const HOUSE_COLORS := [Color("#CF9B74"), Color("#D9B26B"), Color("#C47E66"), Color("#B8A58C"), Color("#9FB0A0"), Color("#C9A27A")]

static var _root: Node3D
static var _full: bool = true
static var _s: float = 1.0
static var _tag: String = "C"
static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}
static var _shapes: Dictionary = {}
static var _sphere: SphereMesh
static var _glow: StandardMaterial3D


# ---------------------------------------------------------------- public interface

static func base_boxes() -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	var depth := 3.0
	# The floor is cut by the sunken canal (z -42..-37, bed top y=-2) that doubles as a sewer route.
	boxes.append({"name": "CitadelFloorSouth", "size": Vector3(SIZE.x, depth, 85.0), "position": Vector3(0.0, -depth * 0.5, 5.5), "role": "floor"})
	boxes.append({"name": "CitadelFloorNorthBank", "size": Vector3(SIZE.x, depth, 6.0), "position": Vector3(0.0, -depth * 0.5, -45.0), "role": "floor"})
	boxes.append({"name": "CitadelCanalBed", "size": Vector3(SIZE.x, 1.0, 5.0), "position": Vector3(0.0, -2.5, -39.5), "role": "floor"})
	var wall_h := WALL_H + 3.0
	boxes.append({"name": "CitadelNorthWall", "size": Vector3(SIZE.x + 2.0, wall_h, 1.0), "position": Vector3(0.0, WALL_H - wall_h * 0.5, -SIZE.y * 0.5 - 0.5), "role": "wall"})
	boxes.append({"name": "CitadelSouthWall", "size": Vector3(SIZE.x + 2.0, wall_h, 1.0), "position": Vector3(0.0, WALL_H - wall_h * 0.5, SIZE.y * 0.5 + 0.5), "role": "wall"})
	boxes.append({"name": "CitadelEastWall", "size": Vector3(1.0, wall_h, SIZE.y), "position": Vector3(SIZE.x * 0.5 + 0.5, WALL_H - wall_h * 0.5, 0.0), "role": "wall"})
	boxes.append({"name": "CitadelWestWall", "size": Vector3(1.0, wall_h, SIZE.y), "position": Vector3(-SIZE.x * 0.5 - 0.5, WALL_H - wall_h * 0.5, 0.0), "role": "wall"})
	return boxes


static func build(root: Node3D, include_landmarks: bool) -> void:
	_root = root
	_full = include_landmarks
	_mats.clear()
	_meshes.clear()
	_shapes.clear()
	_sphere = null
	_glow = null
	_side(1.0, "C")
	_perimeter()
	_canal_center()
	_plaza()
	_town_hall()
	_inn()
	_bell_tower()
	_avenue_center()
	for side in [1.0, -1.0]:
		_side(side, "B" if side > 0.0 else "R")
		_base()
		_north_lane()
		_mid_blocks()
		_south_district()
		_props()
	_root = null


static func spawn_position(team_id: String, slot: int) -> Vector3:
	var side := -1.0
	if team_id == "red":
		side = 1.0
	elif team_id != "blue":
		side = -1.0 if absi(team_id.hash()) % 2 == 0 else 1.0
	var index := clampi(slot, 0, 7)
	var col := index % 4
	var row := floori(float(index) / 4.0)
	return Vector3(side * (44.5 + 3.0 * float(row)), 1.5, (float(col) - 1.5) * 3.0)


static func objective_site(site_id: String) -> Vector3:
	if site_id == "B":
		return Vector3(0.0, 0.0, 28.0)
	return Vector3(0.0, 0.0, -29.0)


static func sky_palette() -> Array:
	return [Color("#2F5F8F"), Color("#E3B887")]


static func ground_surface() -> String:
	return "stone"


static func in_swim_zone(_position: Vector3) -> bool:
	return false


# ---------------------------------------------------------------- low level helpers

static func _side(sign_value: float, tag_value: String) -> void:
	_s = sign_value
	_tag = tag_value


static func _p(v: Vector3) -> Vector3:
	return Vector3(v.x * _s, v.y, v.z)


static func _accent() -> Color:
	return Color("#3F6FD6") if _s > 0.0 else Color("#D2483A")


static func _team_stone() -> Color:
	return Color("#7C8799") if _s > 0.0 else Color("#9A8179")


static func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	var material := _mats.get(key) as StandardMaterial3D
	if material == null:
		material = MapWorldBuilder._material(color)
		_mats[key] = material
	return material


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
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius * 0.9
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 12
		instance.mesh = mesh
		instance.material_override = _mat(color)
		host.add_child(instance)
	_root.add_child(host)
	return host


static func _blob(nm: String, scale_value: Vector3, pos: Vector3, color: Color) -> void:
	if not _full:
		return
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 0.5
		_sphere.height = 1.0
		_sphere.radial_segments = 10
		_sphere.rings = 6
	var instance := MeshInstance3D.new()
	instance.name = "%s_%s" % [nm, _tag]
	instance.mesh = _sphere
	instance.scale = scale_value
	instance.position = _p(pos)
	instance.material_override = _mat(color)
	_root.add_child(instance)


## Straight ramp from `bottom` up to `top`; a thick slab makes a solid wedge.
static func _ramp(nm: String, bottom: Vector3, top: Vector3, width: float, thick: float, color: Color) -> void:
	var b := _p(bottom)
	var t := _p(top)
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


# ---------------------------------------------------------------- prop helpers

static func _crate(nm: String, x: float, z: float, size: Vector3 = Vector3(1.1, 1.1, 1.1), color: Color = C_WOOD) -> void:
	_b(nm, size, Vector3(x, size.y * 0.5, z), color)


static func _barrel(nm: String, x: float, z: float) -> void:
	_cyl(nm, 0.42, 1.05, Vector3(x, 0.525, z), C_WOOD_D)


static func _lamp(nm: String, x: float, z: float) -> void:
	if not _full:
		return
	_b(nm + "P", Vector3(0.14, 3.6, 0.14), Vector3(x, 1.8, z), C_IRON, false)
	if _glow == null:
		_glow = MapWorldBuilder._material(C_GLOW)
		_glow.emission_enabled = true
		_glow.emission = C_GLOW
		_glow.emission_energy_multiplier = 1.4
	var lantern := _b(nm + "L", Vector3(0.42, 0.5, 0.42), Vector3(x, 3.75, z), C_GLOW, false)
	(lantern.get_child(0) as MeshInstance3D).material_override = _glow


static func _tree(nm: String, x: float, z: float, h: float = 3.2) -> void:
	_cyl(nm + "T", 0.28, h, Vector3(x, h * 0.5, z), C_WOOD_D)
	_blob(nm + "C", Vector3(3.4, 2.6, 3.4), Vector3(x, h + 0.7, z), C_LEAF)


static func _cart(nm: String, x: float, z: float, along_x: bool = true) -> void:
	var size := Vector3(2.4, 1.0, 1.3) if along_x else Vector3(1.3, 1.0, 2.4)
	_b(nm, size, Vector3(x, 0.5, z), C_WOOD)
	for side_index in range(2):
		var off := (float(side_index) - 0.5) * 1.5
		if along_x:
			_b("%sW%d" % [nm, side_index], Vector3(0.95, 0.95, 0.12), Vector3(x, 0.48, z + off), C_WOOD_D, false)
		else:
			_b("%sW%d" % [nm, side_index], Vector3(0.12, 0.95, 0.95), Vector3(x + off, 0.48, z), C_WOOD_D, false)


## Market stall: solid counter plus a canopy, rotated about Y (used for the central, symmetric ring).
static func _stall(nm: String, x: float, z: float, rot: float, color: Color) -> void:
	var counter := _b(nm + "K", Vector3(2.6, 0.9, 1.0), Vector3(x, 0.45, z), C_WOOD)
	counter.rotation.y = rot
	if _full:
		var canopy := _b(nm + "R", Vector3(3.0, 0.16, 1.9), Vector3(x, 2.4, z), color, false)
		canopy.rotation.y = rot


static func _banner(nm: String, x: float, y: float, z: float, color: Color, face_x: bool = true) -> void:
	var size := Vector3(0.08, 2.2, 1.0) if face_x else Vector3(1.0, 2.2, 0.08)
	_b(nm, size, Vector3(x, y, z), color, false)


## Tall sight-breaker board wall (3 m, not jumpable).
static func _hoard(nm: String, x: float, z: float, along_x: bool, length: float, color: Color = C_WOOD) -> void:
	var size := Vector3(length, 3.0, 0.5) if along_x else Vector3(0.5, 3.0, length)
	_b(nm, size, Vector3(x, 1.5, z), color)


# ---------------------------------------------------------------- sections (appended below)


## Four walls of a room (wall centres on the rectangle edges). Door arrays: Vector3(centre, width, height).
static func _room(nm: String, x0: float, x1: float, z0: float, z1: float, h: float, thick: float, color: Color, dn: Array = [], ds: Array = [], dw: Array = [], de: Array = []) -> void:
	var e := thick * 0.5
	_wall(nm + "N", true, z0, x0 - e, x1 + e, thick, 0.0, h, color, dn)
	_wall(nm + "S", true, z1, x0 - e, x1 + e, thick, 0.0, h, color, ds)
	_wall(nm + "W", false, x0, z0 + e, z1 - e, thick, 0.0, h, color, dw)
	_wall(nm + "E", false, x1, z0 + e, z1 - e, thick, 0.0, h, color, de)


## Two-storey house. Front faces +z when face > 0 else -z. Ground floor is a solid block or an enterable
## room (front + back door), the roof of the ground floor is a balcony at y 3.2 reached by a ramp from the west.
static func _house(nm: String, x0: float, z0: float, w: float, d: float, face: float, wall_color: Color, roof_color: Color, enter: bool) -> void:
	var cx := x0 + w * 0.5
	var cz := z0 + d * 0.5
	var zf := z0 + d if face > 0.0 else z0
	var zb := z0 if face > 0.0 else z0 + d
	if enter:
		var doors_f: Array = [Vector3(cx, 1.9, 2.5)]
		var doors_b: Array = [Vector3(cx + 1.2, 1.7, 2.4)]
		_wall(nm + "F", true, zf, x0, x0 + w, 0.4, 0.0, 2.8, wall_color, doors_f)
		_wall(nm + "B", true, zb, x0, x0 + w, 0.4, 0.0, 2.8, wall_color, doors_b)
		_wall(nm + "W", false, x0, z0 - 0.2, z0 + d + 0.2, 0.4, 0.0, 2.8, wall_color)
		_wall(nm + "E", false, x0 + w, z0 - 0.2, z0 + d + 0.2, 0.4, 0.0, 2.8, wall_color)
		_b(nm + "Fl", Vector3(w + 0.4, 0.4, d + 0.4), Vector3(cx, 3.0, cz), wall_color)
		_crate(nm + "Cr", x0 + 1.1, cz)
	else:
		_b(nm + "G", Vector3(w, 3.2, d), Vector3(cx, 1.6, cz), wall_color)
	var bz := zf + face * 0.8
	_b(nm + "Bal", Vector3(w + 0.4, 0.4, 1.6), Vector3(cx, 3.0, bz), C_WOOD)
	_b(nm + "Rail", Vector3(w + 0.4, 0.9, 0.16), Vector3(cx, 3.65, zf + face * 1.52), C_WOOD_D)
	var ud := d * 0.62
	var uz := zb + face * ud * 0.5
	_b(nm + "Up", Vector3(w, 3.0, ud), Vector3(cx, 4.7, uz), wall_color.lightened(0.08))
	_ramp(nm + "Rp", Vector3(x0 - 6.2, 0.0, bz), Vector3(x0 - 0.2, 3.2, bz), 1.5, 0.5, C_STONE_D)
	if _full:
		_b(nm + "Rf", Vector3(w + 0.8, 0.35, ud + 0.8), Vector3(cx, 6.375, uz), roof_color, false)
		_b(nm + "Rg", Vector3(w + 0.4, 0.45, 0.4), Vector3(cx, 6.75, uz), C_WOOD_D, false)
		_b(nm + "Ch", Vector3(0.7, 1.8, 0.7), Vector3(x0 + 0.9, 7.0, uz), C_STONE_D, false)
		for k in range(2):
			_b("%sSh%d" % [nm, k], Vector3(0.9, 1.2, 0.08), Vector3(x0 + w * (0.25 + 0.5 * float(k)), 4.6, zb + face * (ud + 0.05)), C_WOOD_D, false)


## Arched stone bridge over the canal (deck top y 1.2 so the sewer bed stays walkable underneath).
static func _bridge(nm: String, x: float) -> void:
	_b(nm + "Deck", Vector3(4.4, 0.5, 5.0), Vector3(x, 0.95, -39.5), C_STONE)
	_ramp(nm + "RpS", Vector3(x, 0.0, -33.0), Vector3(x, 1.2, -37.0), 4.4, 1.0, C_STONE)
	_ramp(nm + "RpN", Vector3(x, 1.2, -42.0), Vector3(x, 0.0, -46.0), 4.4, 1.0, C_STONE)
	for k in range(2):
		var off := (float(k) - 0.5) * 4.0
		_b("%sPar%d" % [nm, k], Vector3(0.4, 0.9, 5.0), Vector3(x + off, 1.65, -39.5), C_STONE_D)
	_b(nm + "Arch", Vector3(4.2, 0.5, 5.3), Vector3(x, 0.4, -39.5), C_STONE_D, false)


# ---------------------------------------------------------------- centre / perimeter

static func _perimeter() -> void:
	for sx: float in [1.0, -1.0]:
		_side(sx, "CB" if sx > 0.0 else "CR")
		_b("CrownW", Vector3(0.5, 0.9, SIZE.y), Vector3(-59.75, 10.45, 0.0), C_STONE_D, false)
		for sz: float in [-1.0, 1.0]:
			var zn := "N" if sz < 0.0 else "S"
			_cyl("Tower" + zn, 3.4, 15.0, Vector3(-57.0, 7.5, sz * 45.0), C_STONE)
			_b("TowerCap" + zn, Vector3(7.4, 0.9, 7.4), Vector3(-57.0, 15.45, sz * 45.0), C_SLATE, false)
			_b("TowerRoof" + zn, Vector3(4.8, 2.2, 4.8), Vector3(-57.0, 17.0, sz * 45.0), C_TERRA, false)
			for i in range(3):
				var bx := -54.0 + 17.0 * float(i)
				_b("Butt%s%d" % [zn, i], Vector3(1.6, 10.0, 1.2), Vector3(bx, 5.0, sz * 47.4), C_STONE_D)
				_banner("WallBan%s%d" % [zn, i], bx + 6.0, 6.5, sz * 47.9, _accent(), false)
	_side(1.0, "C")
	_b("CrownN", Vector3(SIZE.x, 0.9, 0.5), Vector3(0.0, 10.45, -48.25), C_STONE_D, false)
	_b("CrownS", Vector3(SIZE.x, 0.9, 0.5), Vector3(0.0, 10.45, 48.25), C_STONE_D, false)


static func _canal_center() -> void:
	_side(1.0, "C")
	_b("CanalWater", Vector3(SIZE.x - 1.0, 0.1, 4.6), Vector3(0.0, -1.65, -39.5), C_WATER, false)
	_b("LiningS", Vector3(SIZE.x - 1.0, 1.9, 0.1), Vector3(0.0, -1.0, -37.05), C_STONE_D, false)
	_b("LiningN", Vector3(SIZE.x - 1.0, 1.9, 0.1), Vector3(0.0, -1.0, -41.95), C_STONE_D, false)
	_b("Weir", Vector3(1.4, 1.0, 5.0), Vector3(0.0, -1.5, -39.5), C_STONE)
	for sx: float in [1.0, -1.0]:
		_side(sx, "CB" if sx > 0.0 else "CR")
		_b("Grate", Vector3(0.2, 2.2, 4.6), Vector3(-59.5, -0.9, -39.5), C_IRON, false)
		_b("WeirPost", Vector3(0.5, 1.6, 0.5), Vector3(-1.2, -1.2, -37.4), C_STONE_D, false)
	_side(1.0, "C")


# ---------------------------------------------------------------- central landmarks

static func _plaza() -> void:
	_side(1.0, "C")
	_b("PlazaInlay", Vector3(30.0, 0.05, 28.0), Vector3(0.0, 0.025, 0.0), C_PAVE, false)
	_b("PlazaRing", Vector3(14.0, 0.06, 14.0), Vector3(0.0, 0.03, 0.0), C_SAND, false)
	_cyl("FountBasin", 3.4, 0.9, Vector3(0.0, 0.45, 0.0), C_STONE)
	_cyl("FountWater", 3.0, 0.1, Vector3(0.0, 0.92, 0.0), C_WATER, false)
	_cyl("FountPillar", 0.55, 3.4, Vector3(0.0, 1.7, 0.0), C_STONE_D)
	_blob("FountCrown", Vector3(1.4, 1.0, 1.4), Vector3(0.0, 3.6, 0.0), C_TEAL)
	var stall_colors: Array[Color] = [C_TERRA, C_TEAL, C_OCHRE, C_BRICK]
	var k := 0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_stall("Stall%d" % k, sx * 8.0, sz * 9.5, PI * 0.25 * sx * sz, stall_colors[k])
			_crate("StallCr%d" % k, sx * 11.2, sz * 8.2)
			_barrel("StallBr%d" % k, sx * 11.4, sz * 9.6)
			_b("Bench%d" % k, Vector3(0.6, 0.5, 2.4), Vector3(sx * 13.6, 0.25, sz * 5.0), C_WOOD_D)
			_b("Planter%d" % k, Vector3(2.4, 0.8, 1.0), Vector3(sx * 5.5, 0.4, sz * 3.4), C_STONE_D)
			_tree("PlzTree%d" % k, sx * 11.5, sz * 13.0)
			_lamp("PlzLamp%d" % k, sx * 12.5, sz * 11.0)
			_lamp("PlzLampIn%d" % k, sx * 4.5, sz * 6.8)
			k += 1
	_cart("PlzCartN", -5.5, -12.0)
	_cart("PlzCartS", 5.5, 12.0)
	_b("PlzRubbleA", Vector3(1.4, 0.5, 1.0), Vector3(-3.0, 0.25, 11.5), C_STONE_D)
	_b("PlzRubbleB", Vector3(1.0, 0.4, 1.2), Vector3(3.5, 0.2, -11.0), C_STONE_D)


static func _town_hall() -> void:
	_side(1.0, "C")
	var doors: Array = [Vector3(-3.5, 2.2, 2.5), Vector3(3.5, 2.2, 2.5)]
	_room("Hall", -9.0, 9.0, -23.0, -16.0, 2.8, 0.6, C_STONE, doors, doors)
	_b("HallRoof", Vector3(19.0, 0.4, 8.0), Vector3(0.0, 3.0, -19.5), C_SLATE)
	for i in range(3):
		_b("HallPil%d" % i, Vector3(0.8, 2.8, 0.8), Vector3(-6.0 + 6.0 * float(i), 1.4, -19.5), C_STONE_D)
	_b("HallParN", Vector3(19.0, 0.9, 0.4), Vector3(0.0, 3.65, -23.2), C_STONE_D)
	_b("HallParS", Vector3(19.0, 0.9, 0.4), Vector3(0.0, 3.65, -15.8), C_STONE_D)
	_steps("HallStE", Vector3(13.8, 0.0, -19.5), Vector3(-1.0, 0.0, 0.0), 8, 0.4, 0.6, 2.0, C_STONE_D)
	_steps("HallStW", Vector3(-13.8, 0.0, -19.5), Vector3(1.0, 0.0, 0.0), 8, 0.4, 0.6, 2.0, C_STONE_D)
	_b("ClockShaft", Vector3(4.0, 11.0, 4.0), Vector3(0.0, 8.7, -19.5), C_STONE)
	_b("ClockBand", Vector3(4.8, 0.6, 4.8), Vector3(0.0, 14.5, -19.5), C_SLATE, false)
	_b("ClockRoof", Vector3(3.4, 2.4, 3.4), Vector3(0.0, 16.0, -19.5), C_TERRA, false)
	_b("ClockSpire", Vector3(0.3, 2.2, 0.3), Vector3(0.0, 18.2, -19.5), C_IRON, false)
	for f in range(2):
		var off := (float(f) - 0.5) * 4.2
		_b("ClockFaceZ%d" % f, Vector3(2.2, 2.2, 0.12), Vector3(0.0, 11.5, -19.5 + off), C_CREAM, false)
		_b("ClockFaceX%d" % f, Vector3(0.12, 2.2, 2.2), Vector3(off, 11.5, -19.5), C_CREAM, false)
	_banner("HallBanB", -7.0, 2.0, -15.65, Color("#3F6FD6"), false)
	_banner("HallBanR", 7.0, 2.0, -15.65, Color("#D2483A"), false)
	for sx: float in [-1.0, 1.0]:
		var n := 0 if sx < 0.0 else 1
		_crate("NYardCr%d" % n, sx * 5.2, -31.0)
		_crate("NYardCrB%d" % n, sx * 6.4, -26.2, Vector3(1.0, 0.8, 1.6))
		_barrel("NYardBr%d" % n, sx * 5.4, -32.2)
		_hoard("NYardHoard%d" % n, sx * 4.6, -26.0, true, 3.0, C_WOOD_D)
		_cart("NYardCart%d" % n, sx * 8.0, -34.2)
		_lamp("NYardLamp%d" % n, sx * 7.0, -28.5)


static func _inn() -> void:
	_side(1.0, "C")
	var dn: Array = [Vector3(-3.5, 1.8, 2.4), Vector3(3.5, 1.8, 2.4)]
	var ds: Array = [Vector3(0.0, 1.8, 2.4)]
	_room("Inn", -6.5, 6.5, 37.0, 43.0, 2.8, 0.6, C_PLASTER, dn, ds)
	_b("InnRoof", Vector3(13.6, 0.4, 6.6), Vector3(0.0, 3.0, 40.0), C_TERRA)
	_b("InnParN", Vector3(13.6, 0.9, 0.4), Vector3(0.0, 3.65, 37.2), C_WOOD_D)
	_b("InnParS", Vector3(13.6, 0.9, 0.4), Vector3(0.0, 3.65, 42.8), C_WOOD_D)
	_b("InnBar", Vector3(5.0, 1.0, 0.8), Vector3(-1.5, 0.5, 41.0), C_WOOD_D)
	_b("InnTable", Vector3(1.6, 0.8, 1.6), Vector3(3.5, 0.4, 39.0), C_WOOD)
	_b("InnChimney", Vector3(1.0, 2.6, 1.0), Vector3(5.0, 4.5, 42.2), C_STONE_D)
	_steps("InnStW", Vector3(-11.3, 0.0, 40.0), Vector3(1.0, 0.0, 0.0), 8, 0.4, 0.6, 2.0, C_STONE_D)
	_steps("InnStE", Vector3(11.3, 0.0, 40.0), Vector3(-1.0, 0.0, 0.0), 8, 0.4, 0.6, 2.0, C_STONE_D)
	_b("InnSign", Vector3(1.6, 0.9, 0.1), Vector3(0.0, 2.9, 36.6), C_OCHRE, false)
	_banner("InnBanB", -5.5, 2.0, 36.65, Color("#3F6FD6"), false)
	_banner("InnBanR", 5.5, 2.0, 36.65, Color("#D2483A"), false)
	_cyl("WellBase", 1.1, 0.9, Vector3(0.0, 0.45, 32.5), C_STONE)
	_cyl("WellWater", 0.8, 0.1, Vector3(0.0, 0.92, 32.5), C_WATER, false)
	for sx: float in [-1.0, 1.0]:
		var n := 0 if sx < 0.0 else 1
		_crate("SYardCr%d" % n, sx * 5.2, 25.2)
		_crate("SYardCrB%d" % n, sx * 6.4, 31.0, Vector3(1.0, 0.8, 1.6))
		_barrel("SYardBr%d" % n, sx * 5.4, 34.0)
		_hoard("SYardHoard%d" % n, sx * 4.6, 31.0, true, 3.0, C_WOOD_D)
		_cart("SYardCart%d" % n, sx * 8.0, 24.0, false)
		_lamp("SYardLamp%d" % n, sx * 7.0, 28.5)
		_tree("SYardTree%d" % n, sx * 7.5, 34.5)


static func _bell_tower() -> void:
	for sx: float in [1.0, -1.0]:
		_side(sx, "CB" if sx > 0.0 else "CR")
		_b("BellBase", Vector3(5.0, 3.3, 5.0), Vector3(-23.7, 4.85, 12.5), C_STONE)
		_steps("BellSt", Vector3(-31.0, 3.2, 12.5), Vector3(1.0, 0.0, 0.0), 8, 0.4125, 0.6, 2.0, C_STONE_D)
		_b("BellParN", Vector3(5.0, 0.9, 0.3), Vector3(-23.7, 6.95, 10.15), C_STONE_D)
		_b("BellParS", Vector3(5.0, 0.9, 0.3), Vector3(-23.7, 6.95, 14.85), C_STONE_D)
		_b("BellParE", Vector3(0.3, 0.9, 5.0), Vector3(-21.35, 6.95, 12.5), C_STONE_D)
		_b("BellParW0", Vector3(0.3, 0.9, 1.4), Vector3(-26.05, 6.95, 10.8), C_STONE_D)
		_b("BellParW1", Vector3(0.3, 0.9, 1.4), Vector3(-26.05, 6.95, 14.2), C_STONE_D)
		for i in range(4):
			var px := -25.8 + 4.2 * float(i % 2)
			var pz := 10.2 + 4.6 * floorf(float(i) / 2.0)
			_b("BellPost%d" % i, Vector3(0.4, 3.4, 0.4), Vector3(px, 8.2, pz), C_WOOD_D, false)
		_b("BellRoof", Vector3(5.8, 0.4, 5.8), Vector3(-23.7, 10.1, 12.5), C_SLATE, false)
		_b("BellCap", Vector3(3.2, 1.6, 3.2), Vector3(-23.7, 11.1, 12.5), C_TERRA, false)
		_blob("BellBell", Vector3(1.2, 1.4, 1.2), Vector3(-23.7, 8.6, 12.5), C_OCHRE)
		_banner("BellBan", -23.7, 4.6, 9.95, _accent(), false)
	_side(1.0, "C")


static func _avenue_center() -> void:
	_side(1.0, "C")
	_b("AvenueInlay", Vector3(108.0, 0.04, 12.0), Vector3(0.0, 0.02, 0.0), C_PAVE, false)
	_b("CrossInlayS", Vector3(12.0, 0.04, 30.0), Vector3(0.0, 0.02, 31.0), C_PAVE, false)
	_b("CrossInlayN", Vector3(12.0, 0.04, 24.0), Vector3(0.0, 0.02, -26.0), C_PAVE, false)
	_cyl("SiteMarkA", 3.4, 0.05, Vector3(0.0, 0.03, -29.0), C_SAND, false)
	_cyl("SiteMarkB", 3.4, 0.05, Vector3(0.0, 0.03, 28.0), C_SAND, false)
	_bridge("BridgeC", 0.0)
	for k in range(2):
		var bz := -1.0 if k == 0 else 1.0
		_lamp("BrLamp%d" % k, bz * 3.4, -35.0)
