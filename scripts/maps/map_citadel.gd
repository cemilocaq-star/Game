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
const STYLE := preload("res://scripts/maps/citadel_style.gd")
const HOUSE_COLORS := [Color("#CF9B74"), Color("#D9B26B"), Color("#C47E66"), Color("#B8A58C"), Color("#9FB0A0"), Color("#C9A27A")]

static var _root: Node3D
static var _full: bool = true
static var _s: float = 1.0
static var _tag: String = "C"
static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}
static var _shapes: Dictionary = {}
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
	_glow = null
	_side(1.0, "C")
	_perimeter()
	_canal_center()
	_plaza()
	_town_hall()
	_inn()
	_bell_tower()
	_avenue_center()
	_details_center()
	_details_more_center()
	_details_props_center()
	for side in [1.0, -1.0]:
		_side(side, "B" if side > 0.0 else "R")
		_base()
		_north_lane()
		_mid_blocks()
		_south_district()
		_props()
		_details_side()
		_details_more_side()
		_details_props_side()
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
		_glow = _new_material(C_GLOW)
		_glow.emission_enabled = true
		_glow.emission = C_GLOW
		_glow.emission_energy_multiplier = 1.4
	var lantern := _b(nm + "L", Vector3(0.42, 0.5, 0.42), Vector3(x, 3.75, z), C_GLOW, false)
	(lantern.get_child(0) as MeshInstance3D).material_override = _glow


static func _tree(nm: String, x: float, z: float, h: float = 3.2) -> void:
	_cyl(nm + "T", 0.28, h, Vector3(x, h * 0.5, z), C_WOOD_D)
	_blob(nm + "C", Vector3(3.4, 2.6, 3.4), Vector3(x, h + 0.7, z), C_LEAF)
	_blob(nm + "C2", Vector3(2.3, 1.9, 2.3), Vector3(x + 0.75, h + 0.15, z + 0.4), C_LEAF.lightened(0.12))
	_cyl(nm + "Pad", 1.7, 0.06, Vector3(x, 0.03, z), C_LEAF.darkened(0.3), false)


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
	_b(nm + "PlankBal", Vector3(w + 0.4, 0.4, 1.6), Vector3(cx, 3.0, bz), C_WOOD)
	_b(nm + "Rail", Vector3(w + 0.4, 0.9, 0.16), Vector3(cx, 3.65, zf + face * 1.52), C_WOOD_D)
	var ud := d * 0.62
	var uz := zb + face * ud * 0.5
	_b(nm + "Up", Vector3(w, 3.0, ud), Vector3(cx, 4.7, uz), wall_color.lightened(0.08))
	_ramp(nm + "Rp", Vector3(x0 - 6.2, 0.0, bz), Vector3(x0 - 0.2, 3.2, bz), 1.5, 0.5, C_STONE_D)
	if _full:
		_prism(nm + "Roof", Vector3(w + 0.9, 1.7, ud + 0.9), Vector3(cx, 7.05, uz), roof_color)
		_b(nm + "Ch", Vector3(0.7, 1.8, 0.7), Vector3(x0 + 0.9, 7.0, uz), C_STONE_D, false)
		var lit := (int(absf(x0) + absf(z0))) % 2 == 0
		var front_z := zb + face * (ud + 0.03)
		var back_z := zb - face * 0.03
		for k in range(2):
			var upper_x := x0 + w * (0.25 + 0.5 * float(k))
			var lower_x := x0 + w * (0.2 + 0.6 * float(k))
			_window("%sWf%d" % [nm, k], Vector3(upper_x, 4.7, front_z), true, lit)
			_window("%sWb%d" % [nm, k], Vector3(upper_x, 4.7, back_z), true, not lit)
			_window("%sWg%d" % [nm, k], Vector3(lower_x, 1.5, zf + face * 0.03), true, lit)
			_b("%sSillF%d" % [nm, k], Vector3(1.35, 0.1, 0.22), Vector3(upper_x, 3.9, front_z + face * 0.08), C_STONE, false)
			_b("%sSillB%d" % [nm, k], Vector3(1.35, 0.1, 0.22), Vector3(upper_x, 3.9, back_z - face * 0.08), C_STONE, false)
			_b("%sSillG%d" % [nm, k], Vector3(1.35, 0.1, 0.22), Vector3(lower_x, 0.72, zf + face * 0.11), C_STONE, false)
			_b("%sLintF%d" % [nm, k], Vector3(1.4, 0.14, 0.2), Vector3(upper_x, 5.55, front_z + face * 0.06), C_STONE_D, false)
		_b(nm + "Plinth", Vector3(w + 0.2, 0.4, d + 0.2), Vector3(cx, 0.2, cz), C_STONE_D, false)
		_b(nm + "Belt", Vector3(w + 0.2, 0.2, d + 0.2), Vector3(cx, 3.3, cz), C_STONE_D, false)
		_b(nm + "Corn", Vector3(w + 0.3, 0.22, ud + 0.3), Vector3(cx, 6.05, uz), C_STONE_D, false)
		_b(nm + "Ridge", Vector3(0.22, 0.18, ud + 1.0), Vector3(cx, 7.9, uz), C_WOOD_D, false)
		_b(nm + "Gutter", Vector3(0.1, 3.2, 0.1), Vector3(x0 + w + 0.05, 1.6, zf + face * 0.05), C_IRON, false)
		_b(nm + "FlBox", Vector3(w * 0.55, 0.3, 0.35), Vector3(cx, 4.25, zf + face * 1.52), C_WOOD_D, false)
		var blossoms: Array[Color] = [C_TERRA, C_OCHRE, C_CREAM, C_TERRA]
		for k in range(4):
			_b("%sBlos%d" % [nm, k], Vector3(0.22, 0.22, 0.22), Vector3(cx + (float(k) - 1.5) * w * 0.14, 4.5, zf + face * 1.52), blossoms[k], false)
		if enter:
			_door_frame(nm + "Door", cx, zf + face * 0.22, 1.9, 2.5, true)
		_b(nm + "ChCap", Vector3(0.95, 0.2, 0.95), Vector3(x0 + 0.9, 8.0, uz), C_STONE, false)
		var sign_colors: Array[Color] = [C_TEAL, C_TERRA, C_OCHRE]
		var sign_x := x0 + w * 0.8
		_b(nm + "SignBd", Vector3(0.08, 0.55, 0.9), Vector3(sign_x, 2.45, zf + face * 1.05), sign_colors[int(absf(x0 + z0)) % 3], false)
		for k in range(2):
			_b("%sSignCh%d" % [nm, k], Vector3(0.04, 0.45, 0.04), Vector3(sign_x, 2.9, zf + face * (0.78 + 0.54 * float(k))), C_IRON, false)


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
	_b("Weir", Vector3(1.4, 0.6, 5.0), Vector3(0.0, -1.7, -39.5), C_STONE, false)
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
	_site_zones()
	_bridge("SpanC", 0.0)
	for k in range(2):
		var bz := -1.0 if k == 0 else 1.0
		_lamp("BrLamp%d" % k, bz * 3.4, -35.0)


## Colour coding of the two bomb sites (matches the callout zones): a wide warm disc and a big letter for A,
## a cool one for B, plus two "default plant" crates beside each site for post-plant cover.
static func _site_zones() -> void:
	_side(1.0, "C")
	_cyl("SiteZoneA", 7.5, 0.03, Vector3(0.0, 0.03, -29.0), C_OCHRE, false)
	_cyl("SiteZoneB", 7.5, 0.03, Vector3(0.0, 0.03, 28.0), C_TEAL, false)
	if _full:
		# Readable from the way players come: A from its south, B from the plaza (clear of the well behind the site).
		for site: Array in [["A", -33.6, Color("#FFD28A"), 0.0], ["B", 23.6, Color("#9BE8F5"), 180.0]]:
			var letter := Label3D.new()
			letter.name = "SiteLetter" + str(site[0])
			letter.text = str(site[0])
			letter.font_size = 220
			letter.pixel_size = 0.014
			letter.rotation_degrees = Vector3(-90.0, float(site[3]), 0.0)
			letter.position = Vector3(0.0, 0.09, float(site[1]))
			letter.modulate = site[2]
			letter.outline_size = 24
			letter.outline_modulate = Color(0.1, 0.1, 0.12, 0.85)
			letter.shaded = false
			letter.double_sided = false
			letter.no_depth_test = false
			_root.add_child(letter)
	for sx: float in [-1.0, 1.0]:
		var n := 0 if sx < 0.0 else 1
		_crate("ASiteBox%d" % n, sx * 2.3, -31.4, Vector3(1.3, 1.3, 1.3))
		_crate("BSiteBox%d" % n, sx * 2.3, 30.9, Vector3(1.3, 1.3, 1.3))
	_crate("BSiteBoxLow0", -2.2, 25.4, Vector3(1.1, 0.9, 1.1))
	_crate("BSiteBoxLow1", 2.2, 25.4, Vector3(1.1, 0.9, 1.1))
	# Cover on the approaches of B (it was the more open site): four hoardings on the diagonals, turned
	# across the line to the site, so attackers and defenders each have something to stand behind.
	# A low stone screen in the middle of the way from the plaza (no straight shot from the fountain to the
	# site; two lanes either side of it, each more than 6 m wide).
	_b("BSiteScreen", Vector3(5.0, 3.0, 0.8), Vector3(0.0, 1.5, 21.0), C_STONE_D)
	for sx: float in [-1.0, 1.0]:
		var n := 0 if sx < 0.0 else 1
		_hoard("BSiteCoverN%d" % n, sx * 6.6, 22.0, false, 3.2, C_WOOD_D)
		_hoard("BSiteCoverS%d" % n, sx * 6.6, 34.0, false, 3.2, C_WOOD_D)
		# Plaza side of B: a broken line of hoardings (gaps of 6 m or more stay open for running through).
		_hoard("BSiteCoverP%d" % n, sx * 4.8, 19.0, true, 2.6, C_WOOD_D)
		_hoard("BSiteCoverQ%d" % n, sx * 11.0, 20.5, true, 3.6, C_WOOD_D)
		_hoard("BSiteCoverL%d" % n, sx * 11.5, 28.0, false, 3.4, C_WOOD_D)


# ---------------------------------------------------------------- team base (blue frame, -X)

static func _base() -> void:
	var team := _team_stone()
	var acc := _accent()
	_b("SpawnPad", Vector3(9.0, 0.05, 13.0), Vector3(-46.0, 0.025, 0.0), acc, false)
	# Compound walls (3.4 m, not jumpable) with a door each to the north and south lanes.
	_wall("CmpN", true, -17.0, -60.0, -34.5, 0.8, 0.0, 3.4, C_STONE, [Vector3(-44.0, 3.0, 2.8)])
	_wall("CmpS", true, 17.0, -60.0, -34.5, 0.8, 0.0, 3.4, C_STONE, [Vector3(-44.0, 3.0, 2.8)])
	# Gatehouse wall: 3 m thick, walkable top at y 5, main gate plus two posterns.
	var gate_doors: Array = [Vector3(-9.5, 2.4, 2.6), Vector3(0.0, 6.0, 3.4), Vector3(9.5, 2.4, 2.6)]
	_wall("Gate", false, -36.0, -17.4, 17.4, 3.0, 0.0, 5.0, team, gate_doors)
	_b("GateParE", Vector3(0.4, 1.0, 34.0), Vector3(-34.9, 5.5, 0.0), C_STONE_D)
	_b("GateParW", Vector3(0.4, 0.5, 34.0), Vector3(-37.3, 5.25, 0.0), C_STONE_D, false)
	_steps("GateStN", Vector3(-44.7, 0.0, -13.0), Vector3(1.0, 0.0, 0.0), 12, 0.4167, 0.6, 2.0, C_STONE_D)
	_steps("GateStS", Vector3(-44.7, 0.0, 13.0), Vector3(1.0, 0.0, 0.0), 12, 0.4167, 0.6, 2.0, C_STONE_D)
	_hoard("GateScreen", -32.0, 0.0, false, 3.2, C_WOOD_D)
	_banner("GateBanN", -34.4, 3.8, -6.0, acc, true)
	_banner("GateBanS", -34.4, 3.8, 6.0, acc, true)
	# West wall-walk (y 5) joins the keep roof.
	_b("WallWalk", Vector3(2.5, 5.0, 34.8), Vector3(-58.75, 2.5, 0.0), C_STONE_D)
	_b("WalkRail", Vector3(0.3, 0.9, 34.8), Vector3(-57.65, 5.45, 0.0), C_STONE_D, false)
	# Keep: two rooms joined by a door, two doors to the courtyard, roof at y 5.
	var keep_doors: Array = [Vector3(-4.0, 1.9, 2.5), Vector3(4.0, 1.9, 2.5)]
	_room("Keep", -56.5, -50.5, -9.0, 9.0, 4.6, 0.6, team, [], [], [], keep_doors)
	_wall("KeepMid", true, 0.0, -56.2, -50.8, 0.4, 0.0, 4.6, C_STONE_D, [Vector3(-53.5, 1.8, 2.4)])
	_b("KeepRoof", Vector3(7.5, 0.4, 19.0), Vector3(-53.75, 4.8, 0.0), team)
	_b("KeepParE", Vector3(0.4, 1.0, 19.0), Vector3(-50.2, 5.5, 0.0), C_STONE_D)
	_b("KeepParN", Vector3(7.5, 0.7, 0.3), Vector3(-53.75, 5.35, -9.4), C_STONE_D, false)
	_b("KeepParS", Vector3(7.5, 0.7, 0.3), Vector3(-53.75, 5.35, 9.4), C_STONE_D, false)
	_steps("KeepStN", Vector3(-54.0, 0.0, -16.3), Vector3(0.0, 0.0, 1.0), 12, 0.4167, 0.6, 2.4, C_STONE_D)
	_steps("KeepStS", Vector3(-54.0, 0.0, 16.3), Vector3(0.0, 0.0, -1.0), 12, 0.4167, 0.6, 2.4, C_STONE_D)
	_banner("KeepBan", -50.35, 3.0, 0.0, acc, true)
	_cyl("FlagPole", 0.1, 5.0, Vector3(-54.0, 7.5, 0.0), C_IRON, false)
	_b("Flag", Vector3(0.05, 1.4, 2.2), Vector3(-54.0, 9.2, -1.2), acc, false)
	_crate("KeepCr0", -55.0, -5.0)
	_crate("KeepCr1", -52.0, 5.5)
	_b("KeepTable", Vector3(1.8, 0.8, 1.0), Vector3(-53.5, 0.4, -6.5), C_WOOD)
	_b("KeepCot", Vector3(2.0, 0.5, 0.9), Vector3(-54.5, 0.25, 7.5), C_WOOD_D)
	# Courtyard cover (spawn grid x -49..-43, z -6..6 stays clear).
	_hoard("CyHoardN", -40.5, -7.5, false, 3.4, C_WOOD_D)
	_hoard("CyHoardS", -40.5, 7.5, false, 3.4, C_WOOD_D)
	_crate("CyCr0", -48.6, -9.6)
	_crate("CyCr1", -47.3, -10.2, Vector3(0.9, 0.9, 0.9))
	_barrel("CyBr0", -49.2, 10.0)
	_barrel("CyBr1", -48.1, 10.6)
	_cart("CyCart", -42.0, 10.8, true)
	_lamp("CyLamp0", -44.0, -8.0)
	_lamp("CyLamp1", -44.0, 8.0)
	_tree("CyTree0", -39.0, -15.0)
	_tree("CyTree1", -39.0, 15.0)


# ---------------------------------------------------------------- north lane (canal street)

static func _north_lane() -> void:
	_bridge("SpanW", -30.0)
	# Narrow ramps against the north canal lining lead from the sewer bed up to the bank.
	_ramp("SewA", Vector3(-46.0, -2.0, -41.0), Vector3(-40.0, 0.0, -41.0), 2.0, 1.0, C_STONE_D)
	_ramp("SewB", Vector3(-20.0, -2.0, -41.0), Vector3(-26.0, 0.0, -41.0), 2.0, 1.0, C_STONE_D)
	_ramp("SewC", Vector3(-12.0, -2.0, -41.0), Vector3(-6.0, 0.0, -41.0), 2.0, 1.0, C_STONE_D)
	# Houses on the south bank face the canal; their balconies are reached by west ramps.
	_house("NHouseA", -52.0, -35.5, 6.0, 8.0, -1.0, HOUSE_COLORS[0], C_TERRA, false)
	_house("NHouseB", -40.0, -35.5, 6.0, 8.0, -1.0, HOUSE_COLORS[2], C_SLATE, true)
	# Storage shed in the town-hall yard.
	_room("Shed", -24.0, -17.0, -33.0, -28.0, 2.8, 0.5, C_BRICK, [], [Vector3(-20.5, 1.8, 2.4)])
	_b("ShedRoof", Vector3(7.5, 0.3, 5.5), Vector3(-20.5, 2.95, -30.5), C_SLATE)
	# North bank: quay cover.
	_hoard("NBankH0", -36.0, -44.8, true, 3.2, C_WOOD_D)
	_crate("NBankCr0", -23.0, -44.6)
	_crate("NBankCr1", -22.0, -45.8, Vector3(0.9, 0.9, 0.9))
	_barrel("NBankBr0", -25.0, -45.0)
	_cart("NBankCart", -14.0, -44.5, true)
	_lamp("QuayL0", -26.0, -33.5)
	_lamp("QuayL1", -18.0, -35.5)
	_lamp("QuayL2", -10.0, -35.5)
	_lamp("NBankL0", -20.0, -43.0)
	_lamp("NBankL1", -36.0, -43.0)


# ---------------------------------------------------------------- mid blocks (underpass, arcade, bell access)

static func _mid_blocks() -> void:
	# Landing + ramp that feed the bell-tower stairs (they start at y 3.2).
	_b("BellLand", Vector3(3.0, 3.2, 2.0), Vector3(-32.5, 1.6, 12.5), C_STONE)
	_ramp("BellRp", Vector3(-32.5, 0.0, 19.4), Vector3(-32.5, 3.2, 13.5), 2.0, 0.5, C_STONE_D)
	# Underpass block: a 3.2 m tunnel runs north-south through it, the roof (y 4.2) is a sniper perch.
	_b("UbWest", Vector3(3.9, 4.2, 9.0), Vector3(-18.05, 2.1, 21.5), C_BRICK)
	_b("UbEast", Vector3(3.9, 4.2, 9.0), Vector3(-10.95, 2.1, 21.5), C_BRICK)
	_b("UbLintel", Vector3(3.2, 1.4, 9.0), Vector3(-14.5, 3.5, 21.5), C_BRICK)
	_steps("UbSt", Vector3(-26.0, 0.0, 21.5), Vector3(1.0, 0.0, 0.0), 10, 0.42, 0.6, 2.2, C_STONE_D)
	_b("UbParS", Vector3(11.0, 0.9, 0.4), Vector3(-14.5, 4.65, 25.8), C_STONE_D)
	_b("UbParE", Vector3(0.4, 0.9, 9.0), Vector3(-9.2, 4.65, 21.5), C_STONE_D)
	_b("UbParN", Vector3(11.0, 0.6, 0.3), Vector3(-14.5, 4.5, 17.2), C_STONE_D, false)
	_banner("UbBan", -14.5, 2.6, 17.0, _accent(), false)
	_lamp("UbLamp0", -17.5, 16.5)
	_lamp("UbLamp1", -11.5, 16.5)
	# Arcade north of the avenue: pillars, roof and a back wall with two doors.
	for i in range(4):
		var px := -31.0 + 4.0 * float(i)
		_b("ArcP%dA" % i, Vector3(0.8, 2.8, 0.8), Vector3(px, 1.4, -12.0), C_STONE_D)
		_b("ArcP%dB" % i, Vector3(0.8, 2.8, 0.8), Vector3(px, 1.4, -8.0), C_STONE_D)
	_b("ArcRoof", Vector3(13.6, 0.3, 5.4), Vector3(-25.0, 2.95, -10.0), C_SLATE)
	_wall("ArcBack", true, -13.2, -31.8, -18.2, 0.4, 0.0, 2.8, C_STONE, [Vector3(-28.0, 1.8, 2.2), Vector3(-22.0, 1.8, 2.2)])
	_crate("ArcCr0", -29.0, -10.0)
	_barrel("ArcBr0", -20.0, -11.0)
	# Avenue sight-breakers and cover.
	_hoard("AveH0", -27.0, 2.5, false, 4.0, C_WOOD_D)
	_hoard("AveH1", -21.0, -3.0, false, 4.0, C_WOOD_D)
	_crate("AveCr0", -29.5, -4.4)
	_crate("AveCr1", -28.3, -4.4, Vector3(0.9, 0.9, 0.9))
	_cart("AveCart", -23.5, 4.5, true)
	_barrel("AveBr0", -19.0, 4.8)
	_barrel("AveBr1", -18.0, 4.4)


# ---------------------------------------------------------------- south district (alley, balconies)

static func _south_district() -> void:
	_house("SHouseA", -53.0, 24.5, 6.0, 8.0, 1.0, HOUSE_COLORS[1], C_TERRA, false)
	_house("SHouseB", -40.0, 24.5, 6.0, 8.0, 1.0, HOUSE_COLORS[3], C_SLATE, true)
	_house("SHouseC", -52.0, 39.5, 6.0, 7.0, -1.0, HOUSE_COLORS[4], C_TERRA, true)
	_house("SHouseD", -38.0, 39.5, 6.0, 7.0, -1.0, HOUSE_COLORS[5], C_SLATE, false)
	# Alley (z 34..38): sight-breakers, cover and lamps.
	_hoard("AlleyH0", -45.0, 36.0, false, 2.2, C_WOOD_D)
	_hoard("AlleyH1", -33.0, 36.0, false, 2.2, C_WOOD_D)
	_crate("AlleyCr0", -56.0, 35.4)
	_crate("AlleyCr1", -54.8, 35.0, Vector3(0.9, 0.9, 0.9))
	_barrel("AlleyBr0", -50.5, 35.0)
	_barrel("AlleyBr1", -41.0, 37.0)
	_cart("AlleyCart", -55.0, 36.8, true)
	_lamp("AlleyL0", -39.0, 36.0)
	_lamp("AlleyL1", -49.0, 36.0)
	_lamp("AlleyL2", -29.0, 36.0)
	# South yard west of the inn.
	_crate("SYardW0", -28.0, 26.0)
	_crate("SYardW1", -26.8, 26.6, Vector3(0.9, 0.9, 0.9))
	_barrel("SYardWB", -29.0, 31.0)
	_cart("SYardWC", -30.0, 40.0, false)
	_hoard("SYardWH", -22.0, 29.0, true, 3.2, C_WOOD_D)


# ---------------------------------------------------------------- scenery props

static func _props() -> void:
	_lamp("AveLamp0", -30.0, 5.2)
	_lamp("AveLamp1", -22.0, 5.2)
	_lamp("AveLamp2", -16.5, -5.2)
	_lamp("AveLamp3", -30.0, -5.2)
	_tree("PTree0", -27.0, 31.0)
	_tree("PTree1", -24.0, 41.0)
	_tree("PTree2", -19.0, 33.0)
	_tree("PTree3", -29.0, 46.0)
	_tree("PTreeN0", -28.0, -24.0)
	_tree("PTreeN1", -22.0, -22.0)
	_crate("PCrN0", -12.0, -31.0)
	_barrel("PBrN0", -13.0, -31.5)
	_hoard("PHoardN", -14.0, -27.0, true, 3.0, C_WOOD_D)
	_b("PRubA", Vector3(1.4, 0.6, 1.1), Vector3(-33.0, 0.3, -21.0), C_STONE_D)
	_b("PRubB", Vector3(1.0, 0.45, 1.3), Vector3(-31.8, 0.22, -20.4), C_STONE_D)
	_b("PRubC", Vector3(1.2, 0.5, 1.0), Vector3(-8.0, 0.25, 19.5), C_STONE_D)
	_b("PFenceA", Vector3(5.0, 0.9, 0.12), Vector3(-26.0, 0.45, 20.0), C_WOOD_D)
	_b("PFenceB", Vector3(5.0, 0.9, 0.12), Vector3(-26.0, 0.45, -18.0), C_WOOD_D)
	for i in range(3):
		_banner("PWallBan%d" % i, -59.4, 7.0, -30.0 + 20.0 * float(i), _accent(), true)


# ---------------------------------------------------------------- visual detail (no collision, skipped on the server)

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


## A framed window pane. `faces_z` panes sit on walls that run along x. Lit panes glow warm.
static func _window(nm: String, pos: Vector3, faces_z: bool, lit: bool) -> void:
	if not _full:
		return
	var frame := Vector3(1.25, 1.55, 0.05) if faces_z else Vector3(0.05, 1.55, 1.25)
	var pane := Vector3(0.95, 1.25, 0.08) if faces_z else Vector3(0.08, 1.25, 0.95)
	_b(nm + "Fr", frame, pos, C_WOOD_D, false)
	var host := _b(nm, pane, pos, Color("#33465C"), false)
	if lit and host != null:
		if _glow == null:
			_glow = _new_material(C_GLOW)
			_glow.emission_enabled = true
			_glow.emission = C_GLOW
			_glow.emission_energy_multiplier = 1.4
		(host.get_child(0) as MeshInstance3D).material_override = _glow


## Things shared by both halves: crenellations on the north and south walls, hall and inn windows.
static func _details_center() -> void:
	if not _full:
		return
	_side(1.0, "C")
	for zn: float in [-48.25, 48.25]:
		for i in range(35):
			_b("MerlonNS%d_%d" % [int(zn), i], Vector3(1.0, 1.1, 0.5), Vector3(-51.0 + 3.0 * float(i), 11.45, zn), C_STONE, false)
	for i in range(3):
		var wx := -8.0 + 8.0 * float(i)
		_window("HallWinS%d" % i, Vector3(wx, 1.5, -15.67), true, i != 1)
		_window("HallWinN%d" % i, Vector3(wx, 1.5, -23.33), true, i == 1)
	_window("InnWinN", Vector3(0.0, 1.5, 36.67), true, true)
	_window("InnWinSA", Vector3(-3.5, 1.5, 43.33), true, true)
	_window("InnWinSB", Vector3(3.5, 1.5, 43.33), true, false)
	# Stone bands break up the tall perimeter walls (inner faces at x +-60 and z +-48).
	for by: float in [3.2, 8.0]:
		_b("BandN%d" % int(by), Vector3(SIZE.x, 0.4, 0.3), Vector3(0.0, by, -47.85), C_STONE, false)
		_b("BandS%d" % int(by), Vector3(SIZE.x, 0.4, 0.3), Vector3(0.0, by, 47.85), C_STONE, false)
	_b("PlazaCurbN", Vector3(30.0, 0.12, 0.3), Vector3(0.0, 0.06, -14.2), C_STONE, false)
	_b("PlazaCurbS", Vector3(30.0, 0.12, 0.3), Vector3(0.0, 0.06, 14.2), C_STONE, false)


## Things drawn once per team half (the other half is mirrored): west-wall merlons, keep and gate details, paving.
static func _details_side() -> void:
	if not _full:
		return
	for by: float in [3.2, 8.0]:
		_b("BandW%d" % int(by), Vector3(0.3, 0.4, SIZE.y), Vector3(-59.85, by, 0.0), C_STONE, false)
	for i in range(27):
		_b("MerlonW%d" % i, Vector3(0.6, 1.1, 1.0), Vector3(-59.7, 11.45, -39.0 + 3.0 * float(i)), C_STONE, false)
	for k in range(4):
		var kz := -7.2 if k == 0 else (-1.8 if k == 1 else (1.8 if k == 2 else 7.2))
		_window("KeepWin%d" % k, Vector3(-50.17, 2.4, kz), false, k % 2 == 0)
	for gz: float in [-14.0, -6.5, 6.5, 14.0]:
		_b("GateSlit%d" % int(gz * 2.0), Vector3(0.06, 1.2, 0.25), Vector3(-34.42, 3.4, gz), C_IRON, false)
	_b("CyPave", Vector3(20.0, 0.06, 33.0), Vector3(-47.5, 0.03, 0.0), C_PAVE.darkened(0.08), false)
	_b("AlleyPave", Vector3(28.0, 0.06, 3.4), Vector3(-45.0, 0.03, 36.0), C_STONE_D.lightened(0.1), false)
	_b("NBankPave", Vector3(58.0, 0.06, 2.6), Vector3(-30.0, 0.03, -44.8), C_STONE.lightened(0.1), false)
	_b("AvePaveStripe", Vector3(22.0, 0.06, 0.5), Vector3(-26.0, 0.03, 0.0), C_SAND, false)


# ---------------------------------------------------------------- extra visual detail (no collision)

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


## Wall torch: an iron bracket and a flame.
static func _torch(nm: String, pos: Vector3, faces_z: bool) -> void:
	var bracket := Vector3(0.16, 0.5, 0.16)
	_b(nm + "Br", bracket, pos, C_IRON, false)
	_glow_box(nm + "Fl", Vector3(0.22, 0.3, 0.22), pos + Vector3(0.0, 0.38, 0.0))


## Door frame: two posts and a lintel. `faces_z` doors sit in walls that run along x.
static func _door_frame(nm: String, a: float, b_pos: float, width: float, height: float, faces_z: bool) -> void:
	if not _full:
		return
	var half := width * 0.5 + 0.08
	if faces_z:
		_b(nm + "L", Vector3(width + 0.4, 0.2, 0.16), Vector3(a, height + 0.1, b_pos), C_WOOD_D, false)
		_b(nm + "P0", Vector3(0.16, height, 0.16), Vector3(a - half, height * 0.5, b_pos), C_WOOD_D, false)
		_b(nm + "P1", Vector3(0.16, height, 0.16), Vector3(a + half, height * 0.5, b_pos), C_WOOD_D, false)
	else:
		_b(nm + "L", Vector3(0.16, 0.2, width + 0.4), Vector3(a, height + 0.1, b_pos), C_WOOD_D, false)
		_b(nm + "P0", Vector3(0.16, height, 0.16), Vector3(a, height * 0.5, b_pos - half), C_WOOD_D, false)
		_b(nm + "P1", Vector3(0.16, height, 0.16), Vector3(a, height * 0.5, b_pos + half), C_WOOD_D, false)


## Posts, a front flap and goods for one market stall (rot is the stall's rotation about y).
static func _stall_extras(nm: String, x: float, z: float, rot: float, color: Color) -> void:
	var fwd := Vector3(sin(rot), 0.0, cos(rot))
	var right := Vector3(cos(rot), 0.0, -sin(rot))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var post_pos: Vector3 = Vector3(x, 1.2, z) + right * (1.4 * sx) + fwd * (0.85 * sz)
			_b("%sPost%d%d" % [nm, int(sx), int(sz)], Vector3(0.12, 2.4, 0.12), post_pos, C_WOOD_D, false)
	var flap := _b(nm + "Flap", Vector3(3.0, 0.35, 0.06), Vector3(x, 2.2, z) + fwd * 0.95, color.lightened(0.18), false)
	if flap != null:
		flap.rotation.y = rot
	var fruit: Array[Color] = [C_TERRA, C_OCHRE, C_LEAF]
	for k in range(3):
		var goods := _b("%sGood%d" % [nm, k], Vector3(0.3, 0.22, 0.3), Vector3(x, 1.0, z) + right * ((float(k) - 1.0) * 0.7), fruit[k], false)
		if goods != null:
			goods.rotation.y = rot


static func _details_more_center() -> void:
	if not _full:
		return
	_side(1.0, "C")
	# Fountain: rim, spouts.
	_cyl("FountRim", 3.6, 0.15, Vector3(0.0, 0.97, 0.0), C_STONE.lightened(0.1), false)
	for k in range(4):
		var ang := PI * 0.5 * float(k)
		_b("FountSpout%d" % k, Vector3(0.22, 0.22, 0.5), Vector3(sin(ang) * 0.8, 2.6, cos(ang) * 0.8), C_TEAL, false).rotation.y = ang
	# Plaza checker paving outside the sand ring.
	for ix in range(-8, 7):
		for iz in range(-7, 7):
			var tx := float(ix) * 2.0 + 1.0
			var tz := float(iz) * 2.0 + 1.0
			if absf(tx) < 7.5 and absf(tz) < 7.5:
				continue
			if (ix + iz) % 2 == 0:
				_b("PlzTile_%d_%d" % [ix, iz], Vector3(1.9, 0.05, 1.9), Vector3(tx, 0.03, tz), C_PAVE.darkened(0.09), false)
	var k := 0
	var stall_colors: Array[Color] = [C_TERRA, C_TEAL, C_OCHRE, C_BRICK]
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_stall_extras("Stall%d" % k, sx * 8.0, sz * 9.5, PI * 0.25 * sx * sz, stall_colors[k])
			_b("BenchBack%d" % k, Vector3(0.15, 0.6, 2.4), Vector3(sx * 13.95, 0.8, sz * 5.0), C_WOOD_D, false)
			_b("PlanterTop%d" % k, Vector3(2.2, 0.25, 0.8), Vector3(sx * 5.5, 0.92, sz * 3.4), C_LEAF, false)
			for d in range(3):
				var fc: Color = C_TERRA if d != 1 else C_OCHRE
				_b("PlanterBlos%d_%d" % [k, d], Vector3(0.22, 0.22, 0.22), Vector3(sx * 5.5 + (float(d) - 1.0) * 0.7, 1.15, sz * 3.4), fc, false)
			k += 1
	# Town hall: column bases and capitals, door frames, roof merlons, flags.
	for i in range(3):
		var px := -6.0 + 6.0 * float(i)
		_b("HallPilBase%d" % i, Vector3(1.1, 0.25, 1.1), Vector3(px, 0.125, -19.5), C_STONE, false)
		_b("HallPilCap%d" % i, Vector3(1.1, 0.25, 1.1), Vector3(px, 2.7, -19.5), C_STONE, false)
	for dx: float in [-3.5, 3.5]:
		_door_frame("HallDoorS%d" % int(dx), dx, -15.62, 2.2, 2.2, true)
		_door_frame("HallDoorN%d" % int(dx), dx, -23.38, 2.2, 2.2, true)
	for i in range(10):
		var mx := -8.1 + 1.8 * float(i)
		_b("HallMerS%d" % i, Vector3(0.9, 0.6, 0.4), Vector3(mx, 4.4, -15.8), C_STONE, false)
		_b("HallMerN%d" % i, Vector3(0.9, 0.6, 0.4), Vector3(mx, 4.4, -23.2), C_STONE, false)
	for fx: float in [-8.6, 8.6]:
		_b("HallPole%d" % int(fx), Vector3(0.1, 4.0, 0.1), Vector3(fx, 5.2, -22.6), C_IRON, false)
		_b("HallFlag%d" % int(fx), Vector3(1.3, 0.8, 0.05), Vector3(fx + signf(fx) * -0.7, 6.6, -22.6), Color("#3F6FD6") if fx < 0.0 else Color("#D2483A"), false)
	# Clock tower: corner pilasters, slit windows, hands.
	for cx: float in [-2.05, 2.05]:
		for cz: float in [-2.05, 2.05]:
			_b("ClockPil%d%d" % [int(cx), int(cz)], Vector3(0.5, 11.0, 0.5), Vector3(cx, 8.7, -19.5 + cz), C_STONE_D, false)
	for f in range(2):
		var sgn := (float(f) - 0.5) * 2.0
		_b("ClockHandMZ%d" % f, Vector3(0.1, 0.85, 0.05), Vector3(0.0, 11.9, -19.5 + sgn * 2.2), C_IRON, false)
		_b("ClockHandHZ%d" % f, Vector3(0.7, 0.1, 0.05), Vector3(0.3, 11.5, -19.5 + sgn * 2.2), C_IRON, false)
		_b("ClockHandMX%d" % f, Vector3(0.05, 0.85, 0.1), Vector3(sgn * 2.2, 11.9, -19.5), C_IRON, false)
		_b("ClockHandHX%d" % f, Vector3(0.05, 0.1, 0.7), Vector3(sgn * 2.2, 11.5, -19.2), C_IRON, false)
		_b("ClockSlitZ%d" % f, Vector3(0.7, 2.0, 0.08), Vector3(0.0, 7.5, -19.5 + sgn * 2.02), C_IRON, false)
		_b("ClockSlitX%d" % f, Vector3(0.08, 2.0, 0.7), Vector3(sgn * 2.02, 7.5, -19.5), C_IRON, false)
	# Inn: door frames and a window box, hanging-sign arm.
	for dx: float in [-3.5, 3.5]:
		_door_frame("InnDoorN%d" % int(dx), dx, 36.62, 1.8, 1.8, true)
	_door_frame("InnDoorS", 0.0, 43.38, 1.8, 1.8, true)
	_b("InnWinBox", Vector3(1.2, 0.25, 0.35), Vector3(0.0, 0.75, 36.5), C_WOOD_D, false)
	_b("InnWinBoxTop", Vector3(1.1, 0.15, 0.3), Vector3(0.0, 0.92, 36.5), C_LEAF, false)
	_b("InnSignArm", Vector3(0.1, 0.1, 0.9), Vector3(0.0, 3.4, 36.2), C_IRON, false)
	# Canal: stone courses on both linings, bridge lanterns, sewer grates.
	for cy: float in [-1.0, -1.6]:
		_b("CanalCourseN%d" % int(cy * 10.0), Vector3(118.0, 0.12, 0.06), Vector3(0.0, cy, -41.96), C_STONE_D, false)
		_b("CanalCourseS%d" % int(cy * 10.0), Vector3(118.0, 0.12, 0.06), Vector3(0.0, cy, -37.04), C_STONE_D, false)
	for lx: float in [-2.0, 2.0]:
		for lz: float in [-37.5, -41.5]:
			_lamp("SpanCL%d%d" % [int(lx), int(lz)], lx, lz)
	# Stone bands on the hall shaft hint at floors.
	_b("ClockBandLow", Vector3(4.4, 0.3, 4.4), Vector3(0.0, 6.0, -19.5), C_STONE_D, false)
	# Torches along the north and south walls (between the buttresses).
	for tx: float in [-46.0, -28.0, -8.0, 8.0, 28.0, 46.0]:
		_torch("TorchN%d" % int(tx), Vector3(tx, 6.3, -47.8), true)
		_torch("TorchS%d" % int(tx), Vector3(tx, 6.3, 47.8), true)
	# Arcade lanterns.
	for lx: float in [-29.0, -21.0]:
		_b("ArcCord%d" % int(lx), Vector3(0.04, 0.5, 0.04), Vector3(lx, 2.55, -10.0), C_IRON, false)
		_glow_box("ArcLantern%d" % int(lx), Vector3(0.3, 0.4, 0.3), Vector3(lx, 2.15, -10.0))


static func _details_more_side() -> void:
	if not _full:
		return
	# Avenue checker paving (blue half of the avenue, x -53..-17).
	for ix in range(0, 19):
		for iz in range(-3, 3):
			if (ix + iz) % 2 == 0:
				_b("AveTile_%d_%d" % [ix, iz], Vector3(1.9, 0.05, 1.9), Vector3(-53.0 + 2.0 * float(ix), 0.03, 2.0 * float(iz) + 1.0), C_PAVE.darkened(0.1), false)
	# Courtyard checker paving, leaving the spawn pad clear.
	for ix in range(0, 10):
		for iz in range(-8, 8):
			var tx := -56.5 + 2.0 * float(ix)
			var tz := 2.0 * float(iz) + 1.0
			if tx > -51.0 and tx < -41.0 and absf(tz) < 7.0:
				continue
			if (ix + iz) % 2 == 0:
				_b("CyTile_%d_%d" % [ix, iz], Vector3(1.9, 0.05, 1.9), Vector3(tx, 0.045, tz), C_PAVE.darkened(0.2), false)
	# West wall: pilasters and torches.
	for z: float in [-36.0, -24.0, -12.0, 12.0, 24.0, 36.0]:
		_b("WestPil%d" % int(z), Vector3(1.2, 10.0, 1.6), Vector3(-59.4, 5.0, z), C_STONE_D, false)
		_torch("TorchW%d" % int(z), Vector3(-59.7, 6.3, z + 3.0), false)
	# Keep: door frames, corner turrets, arrow slits.
	for dz: float in [-4.0, 4.0]:
		_door_frame("KeepDoor%d" % int(dz), -50.13, dz, 1.9, 2.5, false)
	for tz: float in [-8.3, 8.3]:
		_cyl("KeepTur%d" % int(tz), 1.1, 2.4, Vector3(-56.3, 6.2, tz), C_STONE, false)
		_b("KeepTurCap%d" % int(tz), Vector3(1.9, 0.25, 1.9), Vector3(-56.3, 7.5, tz), C_SLATE, false)
	for sz: float in [-9.33, 9.33]:
		for k in range(3):
			_b("KeepSlit%d_%d" % [int(sz), k], Vector3(0.25, 1.1, 0.06), Vector3(-55.2 + 2.2 * float(k), 2.8, sz), C_IRON, false)
	# Gate: sconces beside the main gate and hay bales in the courtyard corner.
	for gz: float in [-3.7, 3.7]:
		_torch("GateTorch%d" % int(gz * 10.0), Vector3(-34.4, 3.2, gz), false)
	for hz in range(2):
		_cyl("Hay%d" % hz, 0.55, 0.8, Vector3(-55.5 + 0.3 * float(hz), 0.4, 12.5 + 1.3 * float(hz)), C_SAND, false)
	# Sewer grate at the west end of the canal.
	for k in range(8):
		_b("Grate%d" % k, Vector3(0.08, 1.6, 0.08), Vector3(-59.6, -1.1, -41.8 + 0.6 * float(k)), C_IRON, false)
	_b("GrateTop", Vector3(0.1, 0.1, 5.0), Vector3(-59.6, -0.3, -39.5), C_IRON, false)
	# Bridge lanterns on the west span.
	for lx: float in [-32.0, -28.0]:
		for lz: float in [-37.5, -41.5]:
			_lamp("SpanWL%d%d" % [int(lx), int(lz)], lx, lz)
	# Underpass: jambs and keystones on both mouths, a roof vent.
	for uz: float in [16.95, 26.05]:
		for jx: float in [-16.1, -12.9]:
			_b("UbJamb%d%d" % [int(uz), int(jx)], Vector3(0.25, 2.8, 0.2), Vector3(jx, 1.4, uz), C_STONE_D, false)
		_b("UbKey%d" % int(uz), Vector3(0.6, 0.5, 0.15), Vector3(-14.5, 2.95, uz), C_STONE, false)
	_b("UbVent", Vector3(0.8, 1.2, 0.8), Vector3(-18.0, 4.8, 24.0), C_STONE_D, false)
	# Shed: a gabled roof over the flat slab.
	_prism("ShedRoofP", Vector3(8.0, 1.4, 6.0), Vector3(-20.5, 3.8, -30.5), C_TERRA)


# ---------------------------------------------------------------- low-poly props

## A stone rock (flat-shaded blob).
static func _rock(nm: String, pos: Vector3, size: Vector3) -> void:
	_blob(nm, size, pos + Vector3(0.0, size.y * 0.3, 0.0), C_STONE_D)


## A bush (flat-shaded blob) with a lighter top.
static func _bush(nm: String, x: float, z: float, r: float) -> void:
	_blob(nm, Vector3(r * 1.5, r, r * 1.5), Vector3(x, r * 0.45, z), C_LEAF.darkened(0.08))
	_blob(nm + "T", Vector3(r, r * 0.7, r), Vector3(x + r * 0.2, r * 0.95, z - r * 0.1), C_LEAF.lightened(0.1))


## Two stacked crates plus a sack (decoration only).
static func _goods(nm: String, x: float, z: float, rot: float) -> void:
	var low := _b(nm + "Cr0", Vector3(0.9, 0.7, 0.9), Vector3(x, 0.35, z), C_WOOD, false)
	var top := _b(nm + "Cr1", Vector3(0.65, 0.55, 0.65), Vector3(x + 0.05, 0.97, z), C_WOOD_D, false)
	if low != null:
		low.rotation.y = rot
	if top != null:
		top.rotation.y = rot + 0.4
	_blob(nm + "Sack", Vector3(0.6, 0.7, 0.5), Vector3(x + 0.95, 0.35, z + 0.3), C_SAND)


static func _details_props_center() -> void:
	if not _full:
		return
	_side(1.0, "C")
	# Textured skins over the plain floor and inner wall faces (the base boxes only carry a flat colour).
	var floor_color := Color("#8E8573")
	var wall_color := Color("#8A8478")
	_b("SkinFloorS", Vector3(119.9, 0.04, 85.0), Vector3(0.0, 0.02, 5.5), floor_color, false)
	_b("SkinFloorN", Vector3(119.9, 0.04, 6.0), Vector3(0.0, 0.02, -45.0), floor_color, false)
	_b("SkinBed", Vector3(119.9, 0.04, 5.0), Vector3(0.0, -1.98, -39.5), C_STONE_D, false)
	_b("SkinWallN", Vector3(119.9, 10.0, 0.06), Vector3(0.0, 5.0, -47.97), wall_color, false)
	_b("SkinWallS", Vector3(119.9, 10.0, 0.06), Vector3(0.0, 5.0, 47.97), wall_color, false)
	for sx: float in [-1.0, 1.0]:
		_b("SkinWallEW%d" % int(sx), Vector3(0.06, 10.0, 5.0), Vector3(sx * 59.97, 5.0, -45.5), wall_color, false)
		_b("SkinWallEE%d" % int(sx), Vector3(0.06, 10.0, 84.0), Vector3(sx * 59.97, 5.0, 6.0), wall_color, false)
	var k := 0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_bush("FountBush%d" % k, sx * 2.6, sz * 5.6, 0.9)
			_goods("StallGoods%d" % k, sx * 8.0, sz * 12.6, 0.3 * sx * sz)
			k += 1
	# North and south walls: stone buttresses between the torches.
	for x: float in [-38.0, -18.0, 18.0, 38.0]:
		for z: float in [-47.4, 47.4]:
			_b("NSPil%d_%d" % [int(x), int(z)], Vector3(1.6, 10.0, 1.2), Vector3(x, 5.0, z), C_STONE_D, false)
	# Moss patches on the north and south walls.
	for x: float in [-52.0, -30.0, 4.0, 26.0, 50.0]:
		_b("MossN%d" % int(x), Vector3(1.8, 1.3, 0.06), Vector3(x, 0.7, -47.96), C_MOSS, false)
		_b("MossS%d" % int(x), Vector3(1.8, 1.3, 0.06), Vector3(x + 3.0, 0.7, 47.96), C_MOSS, false)
	# Wooden benches beside the town hall.
	_b("HallBench", Vector3(2.6, 0.5, 0.7), Vector3(-6.0, 0.25, -14.9), C_WOOD, false)
	_b("HallBenchR", Vector3(2.6, 0.5, 0.7), Vector3(6.0, 0.25, -14.9), C_WOOD, false)


static func _details_props_side() -> void:
	# Courtyard well: the stone ring is solid (also on the server); the rest is decoration.
	_cyl("WellRing", 1.0, 0.9, Vector3(-47.0, 0.45, 13.0), C_STONE, true)
	if not _full:
		return
	_cyl("WellWater", 0.75, 0.05, Vector3(-47.0, 0.92, 13.0), C_WATER, false)
	for sx: float in [-0.85, 0.85]:
		_b("WellPost%d" % int(sx * 10.0), Vector3(0.14, 2.2, 0.14), Vector3(-47.0 + sx, 2.0, 13.0), C_WOOD_D, false)
	_prism("WellRoof", Vector3(2.4, 0.9, 1.8), Vector3(-47.0, 3.55, 13.0), C_TERRA)
	_b("WellBeam", Vector3(1.8, 0.12, 0.12), Vector3(-47.0, 2.8, 13.0), C_IRON, false)
	_b("WellBucket", Vector3(0.3, 0.3, 0.3), Vector3(-47.0, 2.2, 13.0), C_WOOD, false)
	# Bushes along the west wall, rocks on the canal bank.
	for z: float in [-30.0, -18.0, 18.0, 30.0]:
		_bush("WestBush%d" % int(z), -58.7, z, 0.8)
	for x: float in [-52.0, -44.0, -26.0]:
		_rock("BankRock%d" % int(x), Vector3(x, 0.0, -36.5), Vector3(1.3, 0.8, 1.0))
	for z: float in [-40.0, -6.0, 22.0, 40.0]:
		_b("MossW%d" % int(z), Vector3(0.06, 1.4, 1.6), Vector3(-59.96, 0.75, z), C_MOSS, false)
	# Keep: a stone step in front of each door.
	for dz: float in [-4.0, 4.0]:
		_b("KeepStep%d" % int(dz), Vector3(1.0, 0.2, 2.6), Vector3(-49.6, 0.1, dz), C_STONE_D, false)
	# Barrels and crates against the gatehouse inside the courtyard.
	_goods("GateGoods", -40.0, -12.0, 0.2)
	_goods("GateGoods2", -40.0, 12.0, -0.2)
	for k in range(3):
		_cyl("GateBarrel%d" % k, 0.42, 0.9, Vector3(-40.0 - 0.9 * float(k), 0.45, -14.6), C_WOOD_D, false)
