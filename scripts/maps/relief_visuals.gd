extends Node3D
## Real brick, ashlar and paving relief (render only). The walls' and floors' brick pattern used to be a flat texture; this
## pass puts a raised body of real geometry on every brick, stone block and paving slab near the player, on exactly the
## spots where the texture draws a unit (wall_textures.gd `units()`), so a brick is a solid thing that catches light on its
## edges, casts a fine silhouette against a low sun and is seen from the side, not a picture of one.
##
## Cost control (phones first):
##   * the map is scanned once into plain data (faces); nothing is built until the player is near;
##   * the world is cut into CELL metre cells; a cell is built when it comes within `range` of the camera and freed again
##     when it is far away, a few cells per update (4 Hz), so the cost is bounded by `range`, not by the size of the map;
##   * one MultiMeshInstance3D per (cell, wall material): every unit is the same 10 triangle slab, scaled to the unit;
##   * no collision, no shadow casting, no light: collision, line of sight and hit boxes cannot change.
## Units hidden behind another box (wall meets wall, objects on the floor) are skipped, and so are the plinth and cornice bands
## that trim_visuals.gd draws over the same wall, so the two never overlap.

const WALL_TEXTURES := preload("res://scripts/maps/wall_textures.gd")
const STYLE := preload("res://scripts/maps/citadel_style.gd")
const TRIM := preload("res://scripts/maps/trim_visuals.gd")

const NODE_NAME := "ReliefVisuals"
const CELL := 6.0
const UPDATE_SECONDS := 0.25
## Raised height of a unit, metres.
const DEPTH := {"brick": 0.05, "stone": 0.07, "cobble": 0.035}
## Nothing smaller than this is built (slivers at a wall's end).
const MIN_SIDE := 0.08
const MIN_AREA_SHARE := 0.25
const MIN_FACE := 0.5
const COVER_PROBE := 0.07
## Walkable tops lower than this get paving relief.
const FLOOR_TOP_MAX := 0.7
## Cells built per update (the first update after attach builds `FIRST_FILL`).
const BUILDS_PER_UPDATE := 2
const FIRST_FILL := 24
const KEEP_EXTRA := 14.0
const HIDE_EXTRA := 3.0
const SIDE_SHADE := 0.78

static var _slab: ArrayMesh

## Metres from the camera within which the relief exists. 0 switches it off.
var range_metres := 0.0
var faces: Array[Dictionary] = []
var boxes: Array[Dictionary] = []
var cell_faces: Dictionary = {}
var cell_boxes: Dictionary = {}
var cells: Dictionary = {}
var stats := {"built": 0, "freed": 0, "instances": 0}
var _timer := 0.0
var _materials: Dictionary = {}
var _filled := false
var _last_at := Vector3(1e9, 0.0, 1e9)


## Scans `map_root` and adds the node. Call before static_world_batcher.merge_static, which replaces the boxes that are read here.
static func attach(map_root: Node3D, settings: Dictionary) -> Node3D:
	var existing := map_root.get_node_or_null(NODE_NAME)
	if existing != null:
		existing.configure(settings)
		return existing
	var node: Node3D = (load("res://scripts/maps/relief_visuals.gd") as GDScript).new()
	node.name = NODE_NAME
	node.scan(map_root)
	map_root.add_child(node)
	node.configure(settings)
	return node


func configure(settings: Dictionary) -> void:
	range_metres = float(settings.get("relief_range", 0.0))
	# OXENWAR_RELIEF=0 switches the pass off (before/after pictures, A/B timing)
	if OS.get_environment("OXENWAR_RELIEF") == "0":
		range_metres = 0.0
	if range_metres <= 0.0:
		clear()
	set_process(range_metres > 0.0)


func clear() -> void:
	for key: Vector2i in cells.keys():
		_free_cell(key)
	_filled = false


# ---------------------------------------------------------------------------------------------------- scan

## Reads every axis-aligned box mesh below `map_root` into plain data.
func scan(map_root: Node3D) -> void:
	faces.clear()
	boxes.clear()
	cell_faces.clear()
	cell_boxes.clear()
	var stack: Array[Node] = [map_root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			if child.name == NODE_NAME or child.name == TRIM.ROOT_NAME or child.name == "WaterVisuals":
				continue
			stack.append(child)
		var instance := node as MeshInstance3D
		if instance == null or not (instance.mesh is BoxMesh) or not instance.visible:
			continue
		var placed := instance.global_transform
		if not _axis_aligned(placed.basis):
			continue
		var size: Vector3 = (instance.mesh as BoxMesh).size * placed.basis.get_scale()
		var centre := placed.origin
		boxes.append({"min": centre - size * 0.5, "max": centre + size * 0.5})
		var material := instance.material_override as StandardMaterial3D
		var kind := _kind_of(material)
		if kind.is_empty():
			continue
		_add_faces(instance, kind, material, centre, size)
	for index in range(boxes.size()):
		for key in _cells_of(boxes[index].min.x, boxes[index].max.x, boxes[index].min.z, boxes[index].max.z):
			if not cell_boxes.has(key):
				cell_boxes[key] = []
			cell_boxes[key].append(index)
	for index in range(faces.size()):
		var face: Dictionary = faces[index]
		var box := _face_box(face)
		for key in _cells_of(box[0], box[1], box[2], box[3]):
			if not cell_faces.has(key):
				cell_faces[key] = []
			cell_faces[key].append(index)


static func _axis_aligned(basis: Basis) -> bool:
	return absf(absf(basis.x.x) - 1.0) < 0.001 and absf(absf(basis.y.y) - 1.0) < 0.001 and absf(absf(basis.z.z) - 1.0) < 0.001


static func _kind_of(material: StandardMaterial3D) -> String:
	if material == null or material.albedo_texture == null or material.albedo_color.a < 0.99:
		return ""
	for kind: String in ["brick", "stone", "cobble"]:
		if material.albedo_texture == STYLE.texture(kind):
			return kind
	return ""


## Face records. axis: normal axis (0 x, 1 y, 2 z); sign: +1/-1; plane: coordinate of the face along the axis;
## a0..a1 and b0..b1: the face's extent along its two tangent axes (a: x or z, b: y or z for floors).
func _add_faces(instance: MeshInstance3D, kind: String, material: StandardMaterial3D, centre: Vector3, size: Vector3) -> void:
	var low := centre - size * 0.5
	var high := centre + size * 0.5
	if kind != "cobble" and size.y >= 0.6:
		# trim_visuals.gd draws a plinth and a cornice over these walls: leave their bands free
		var bands: Array[Vector2] = []
		if not TRIM.wall_spec(instance.get_parent()).is_empty():
			if low.y <= 0.1 and size.y >= TRIM.MIN_PLINTH_WALL:
				bands.append(Vector2(low.y - 0.1, low.y + TRIM.PLINTH_HEIGHT + 0.02))
			if high.y >= TRIM.MIN_CORNICE_TOP and size.y >= TRIM.CORNICE_HEIGHT + TRIM.CORNICE_DROP + 0.2:
				bands.append(Vector2(high.y - TRIM.CORNICE_DROP - TRIM.CORNICE_HEIGHT - 0.02, high.y + 0.1))
		if size.z >= MIN_FACE:
			for sign in [1, -1]:
				faces.append({"kind": kind, "axis": 0, "sign": sign, "plane": high.x if sign > 0 else low.x, "a0": low.z, "a1": high.z, "b0": low.y, "b1": high.y, "material": material, "bands": bands})
		if size.x >= MIN_FACE:
			for sign in [1, -1]:
				faces.append({"kind": kind, "axis": 2, "sign": sign, "plane": high.z if sign > 0 else low.z, "a0": low.x, "a1": high.x, "b0": low.y, "b1": high.y, "material": material, "bands": bands})
	if high.y <= FLOOR_TOP_MAX and size.x >= 1.0 and size.z >= 1.0:
		faces.append({"kind": kind, "axis": 1, "sign": 1, "plane": high.y, "a0": low.x, "a1": high.x, "b0": low.z, "b1": high.z, "material": material, "bands": []})


## [min x, max x, min z, max z] of a face in the world.
static func _face_box(face: Dictionary) -> Array:
	match int(face.axis):
		0:
			return [face.plane - 0.1, face.plane + 0.1, face.a0, face.a1]
		2:
			return [face.a0, face.a1, face.plane - 0.1, face.plane + 0.1]
		_:
			return [face.a0, face.a1, face.b0, face.b1]


static func _cells_of(x0: float, x1: float, z0: float, z1: float) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for cx in range(int(floorf(x0 / CELL)), int(floorf(x1 / CELL)) + 1):
		for cz in range(int(floorf(z0 / CELL)), int(floorf(z1 / CELL)) + 1):
			found.append(Vector2i(cx, cz))
	return found


# ---------------------------------------------------------------------------------------------------- update

func _process(delta: float) -> void:
	_timer += delta
	if _timer < UPDATE_SECONDS:
		return
	_timer = 0.0
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		update_now(camera.global_position)


## One update for a camera at `at`: builds the nearest missing cells, shows what is within range, frees what is far.
## Public for tests. Returns the number of cells built.
func update_now(at: Vector3, build_limit: int = -1) -> int:
	if range_metres <= 0.0:
		return 0
	# a jump (respawn, spectator or kill camera) refills like the first update instead of trickling in
	if Vector2(at.x - _last_at.x, at.z - _last_at.z).length() > CELL * 2.0:
		_filled = false
	_last_at = at
	var limit := build_limit if build_limit >= 0 else (BUILDS_PER_UPDATE if _filled else FIRST_FILL)
	var wanted: Array = []
	var reach := int(ceilf(range_metres / CELL)) + 1
	var centre := Vector2i(int(floorf(at.x / CELL)), int(floorf(at.z / CELL)))
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var key := centre + Vector2i(dx, dz)
			if not cell_faces.has(key):
				continue
			var distance := _distance_to_cell(at, key)
			if distance <= range_metres:
				wanted.append([distance, key])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var built := 0
	for entry: Array in wanted:
		var key: Vector2i = entry[1]
		if cells.has(key):
			continue
		if built >= limit:
			break
		_build_cell(key)
		built += 1
	_filled = true
	for key: Vector2i in cells.keys():
		var distance := _distance_to_cell(at, key)
		var holder: Node3D = cells[key]
		if distance > range_metres + KEEP_EXTRA:
			_free_cell(key)
		else:
			var shown := distance <= range_metres or (holder.visible and distance <= range_metres + HIDE_EXTRA)
			holder.visible = shown
	return built


static func _distance_to_cell(at: Vector3, key: Vector2i) -> float:
	var x0 := key.x * CELL
	var z0 := key.y * CELL
	var dx := maxf(maxf(x0 - at.x, at.x - (x0 + CELL)), 0.0)
	var dz := maxf(maxf(z0 - at.z, at.z - (z0 + CELL)), 0.0)
	return sqrt(dx * dx + dz * dz)


func _free_cell(key: Vector2i) -> void:
	var holder: Node3D = cells.get(key)
	if holder != null and is_instance_valid(holder):
		stats.instances -= int(holder.get_meta("instances", 0))
		remove_child(holder)
		holder.queue_free()
	cells.erase(key)
	stats.freed += 1


## Total instances currently alive.
func instance_count() -> int:
	return int(stats.instances)


# ---------------------------------------------------------------------------------------------------- build

func _build_cell(key: Vector2i) -> void:
	var holder := Node3D.new()
	holder.name = "Cell_%d_%d" % [key.x, key.y]
	var groups: Dictionary = {}
	var seen: Dictionary = {}
	var x_lo := key.x * CELL
	var z_lo := key.y * CELL
	for index: int in cell_faces[key]:
		var face: Dictionary = faces[index]
		_units_of(face, x_lo, z_lo, key, groups, seen)
	var total := 0
	for material_id in groups:
		var group: Dictionary = groups[material_id]
		var transforms: Array = group.transforms
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = slab_mesh()
		multi.instance_count = transforms.size()
		for i in range(transforms.size()):
			multi.set_instance_transform(i, transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		instance.material_override = _relief_material(group.material)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.name = "Units_%d" % total
		holder.add_child(instance)
		total += transforms.size()
	holder.set_meta("instances", total)
	stats.instances += total
	stats.built += 1
	add_child(holder)
	cells[key] = holder


func _units_of(face: Dictionary, x_lo: float, z_lo: float, key: Vector2i, groups: Dictionary, seen: Dictionary) -> void:
	var kind: String = face.kind
	var axis: int = face.axis
	var sign_n: int = face.sign
	var tile := STYLE.tile_metres(kind)
	var scale_px := tile / float(WALL_TEXTURES.SIZE)
	# texture coordinates (u, v) in metres as Godot's world triplanar mapping produces them
	var su := 1.0
	var sv := -1.0
	if axis == 0:
		su = -1.0
	elif axis == 1:
		sv = 1.0
	var u_a: float = minf(su * face.a0, su * face.a1)
	var u_b: float = maxf(su * face.a0, su * face.a1)
	var v_a: float = minf(sv * face.b0, sv * face.b1)
	var v_b: float = maxf(sv * face.b0, sv * face.b1)
	var depth: float = DEPTH[kind]
	var normal := Vector3.ZERO
	normal[axis] = float(sign_n)
	var tangent_a := Vector3.RIGHT if axis != 0 else Vector3.BACK
	var tangent_b := Vector3.UP if axis != 1 else Vector3.BACK
	if tangent_a.cross(tangent_b).dot(normal) < 0.0:
		tangent_a = -tangent_a
	var units := _unit_rects(kind)
	for tx in range(int(floorf(u_a / tile)) - 1, int(floorf(u_b / tile)) + 2):
		for ty in range(int(floorf(v_a / tile)) - 1, int(floorf(v_b / tile)) + 2):
			for rect: Rect2 in units:
				var r0 := rect.position.x * scale_px + tx * tile
				var r1 := (rect.position.x + rect.size.x) * scale_px + tx * tile
				var s0 := rect.position.y * scale_px + ty * tile
				var s1 := (rect.position.y + rect.size.y) * scale_px + ty * tile
				var cu0 := maxf(r0, u_a)
				var cu1 := minf(r1, u_b)
				var cv0 := maxf(s0, v_a)
				var cv1 := minf(s1, v_b)
				if cu1 - cu0 < MIN_SIDE or cv1 - cv0 < MIN_SIDE:
					continue
				if (cu1 - cu0) * (cv1 - cv0) < MIN_AREA_SHARE * (r1 - r0) * (s1 - s0):
					continue
				# back to the world: a along its axis, b along its axis
				var a_lo := cu0 if su > 0.0 else -cu1
				var a_hi := cu1 if su > 0.0 else -cu0
				var b_lo := cv0 if sv > 0.0 else -cv1
				var b_hi := cv1 if sv > 0.0 else -cv0
				var ca := (a_lo + a_hi) * 0.5
				var cb := (b_lo + b_hi) * 0.5
				var width := a_hi - a_lo
				var height := b_hi - b_lo
				var origin := Vector3.ZERO
				origin[axis] = face.plane - normal[axis] * 0.004
				var a_axis := 0 if axis != 0 else 2
				var b_axis := 1 if axis != 1 else 2
				origin[a_axis] = ca
				origin[b_axis] = cb
				# a unit belongs to the cell its centre is in
				if origin.x < x_lo or origin.x >= x_lo + CELL or origin.z < z_lo or origin.z >= z_lo + CELL:
					continue
				if _in_band(face.bands, origin.y, height) and axis != 1:
					continue
				var id := "%d|%d|%d|%d" % [axis * 2 + (1 if sign_n > 0 else 0), roundi(face.plane * 100.0), roundi(ca * 100.0), roundi(cb * 100.0)]
				if seen.has(id):
					continue
				seen[id] = true
				if _covered(origin + normal * COVER_PROBE):
					continue
				var unit_transform := Transform3D(Basis(tangent_a * width, tangent_b * height, normal * (depth + 0.004)), origin)
				# one draw per wall material and cell
				var material: StandardMaterial3D = face.material
				var material_id := material.get_instance_id()
				if not groups.has(material_id):
					groups[material_id] = {"material": material, "transforms": []}
				groups[material_id].transforms.append(unit_transform)


static func _in_band(bands: Array, y: float, height: float) -> bool:
	for band: Vector2 in bands:
		if y + height * 0.5 > band.x and y - height * 0.5 < band.y:
			return true
	return false


## True when `point` is inside one of the scanned boxes (a wall or object in front of the unit).
func _covered(point: Vector3) -> bool:
	var key := Vector2i(int(floorf(point.x / CELL)), int(floorf(point.z / CELL)))
	if not cell_boxes.has(key):
		return false
	for index: int in cell_boxes[key]:
		var box: Dictionary = boxes[index]
		var low: Vector3 = box.min
		var high: Vector3 = box.max
		if point.x > low.x + 0.01 and point.x < high.x - 0.01 and point.y > low.y + 0.01 and point.y < high.y - 0.01 and point.z > low.z + 0.01 and point.z < high.z - 0.01:
			return true
	return false


static var _unit_cache: Dictionary = {}


static func _unit_rects(kind: String) -> Array[Rect2]:
	if not _unit_cache.has(kind):
		_unit_cache[kind] = WALL_TEXTURES.units(kind)
	return _unit_cache[kind]


## The wall's own material with vertex colour on: the front keeps the wall's texture and tint, the four sides are a little darker.
func _relief_material(source: StandardMaterial3D) -> StandardMaterial3D:
	var key := source.get_instance_id()
	var cached := _materials.get(key) as StandardMaterial3D
	if cached == null:
		cached = source.duplicate() as StandardMaterial3D
		cached.vertex_color_use_as_albedo = true
		_materials[key] = cached
	return cached


## Unit slab: x and y in -0.5..0.5, z from 0 (on the wall) to 1 (the raised front); front and four sides, 10 triangles.
static func slab_mesh() -> ArrayMesh:
	if _slab != null:
		return _slab
	var faces_def: Array = [
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0), 1.0],
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), SIDE_SHADE],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0), SIDE_SHADE],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0), SIDE_SHADE],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), SIDE_SHADE],
	]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for face: Array in faces_def:
		var n: Vector3 = face[0]
		var u: Vector3 = face[1]
		var v: Vector3 = face[2]
		var shade: float = face[3]
		var first := vertices.size()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			vertices.append((n + u * corner.x + v * corner.y) * 0.5 + Vector3(0, 0, 0.5))
			normals.append(n)
			colours.append(Color(shade, shade, shade))
		var flip := u.cross(v).dot(n) > 0.0
		for i in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
			indices.append(first + i)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	_slab = ArrayMesh.new()
	_slab.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _slab
