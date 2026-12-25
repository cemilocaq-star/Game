extends RefCounted
## IP-5: plinth (base course) and cornice (eaves band) on the Citadel's wall-like boxes. Pure rendering:
## every trim piece is one MeshInstance3D without a body, shape, light or particle, drawn a few centimetres outside
## the wall it belongs to, so collision, line of sight and hit boxes cannot change. The pieces carry the wall's own
## material (same texture, same look) with a darker (plinth) or lighter (cornice) tint, which lets the static batcher
## (static_world_batcher.gd) merge them into the batches the walls already live in: no new draw calls.
##
## Wall-like = solid axis-aligned box of brick, stone or plaster, 0.3..3.0 m thick, at least 1 m long.
##   plinth : stands on the ground (bottom <= 0.1 m) and is at least 2.0 m tall
##   cornice: its top is at least 2.5 m above the ground (door lintels qualify, so a cornice runs over doors)
## The cornice sits 0.12 m under the wall top so its top face never shares a plane with the wall's top face (no z-fight).

const ROOT_NAME := "TrimVisuals"
const PLINTH_HEIGHT := 0.5
const PLINTH_OUT := 0.09
const CORNICE_HEIGHT := 0.3
const CORNICE_OUT := 0.16
const CORNICE_DROP := 0.12
const MIN_LENGTH := 1.0
## Quality 1 (Mobile-Low, Desktop-Low): runs shorter than this get no trim, the cheapest cut that keeps long facades readable.
const LOW_MIN_RUN := 4.0
const MIN_THICK := 0.3
const MAX_THICK := 3.0
const MIN_PLINTH_WALL := 2.0
const MIN_CORNICE_TOP := 2.5
const PLINTH_TINT := 0.58
const CORNICE_TINT := 1.2
## Only masonry gets trim: wooden hoardings, tile roofs, foliage and ground do not.
const MASONRY := ["brick", "stone", "plaster"]
const STYLE := preload("res://scripts/maps/citadel_style.gd")

static var _plinth_mesh: ArrayMesh
static var _cornice_mesh: ArrayMesh


## Adds the trim under a "TrimVisuals" child of map_root (once). Returns {plinths, cornices, triangles, skipped}.
## `quality` 0 = none, 1 = cornice only (cheapest), 2 = plinth + cornice.
static func apply(map_root: Node3D, quality: int = 2) -> Dictionary:
	var existing := map_root.get_node_or_null(ROOT_NAME)
	if existing != null:
		return {"plinths": int(existing.get_meta("plinths", 0)), "cornices": int(existing.get_meta("cornices", 0)), "triangles": int(existing.get_meta("triangles", 0)), "skipped": 0}
	var result := {"plinths": 0, "cornices": 0, "triangles": 0, "skipped": 0, "stairs": 0}
	if quality <= 0:
		return result
	var holder := Node3D.new()
	holder.name = ROOT_NAME
	var materials: Dictionary = {}
	# Runs of collinear boxes (a wall cut by doors into segments and lintels) share one piece: fewer triangles, and no end caps buried
	# inside the wall. Key = kind, axis, fixed coordinate, thickness and the height the piece hangs from, plus the wall colour.
	var runs: Dictionary = {}
	var specs: Array = []
	for child in map_root.get_children():
		var found := wall_spec(child)
		if not found.is_empty():
			found.node = child
			specs.append(found)
	var stairs := _stair_blocks(specs)
	result.stairs = stairs.size()
	for spec: Dictionary in specs:
		var child: Node3D = spec.node
		if stairs.has(child):
			continue
		var host: Node3D = child
		var source: MeshInstance3D = spec.mesh
		var size: Vector3 = spec.size
		var base := host.position.y - size.y * 0.5
		var top := host.position.y + size.y * 0.5
		if maxf(size.x, size.z) < MIN_LENGTH:
			result.skipped += 1
			continue
		var along_x := size.x >= size.z
		var fixed := host.position.z if along_x else host.position.x
		var centre := host.position.x if along_x else host.position.z
		var length := size.x if along_x else size.z
		var thick := size.z if along_x else size.x
		var colour := (source.material_override as StandardMaterial3D).albedo_color.to_html()
		var kinds: Array = []
		if quality >= 2 and base <= 0.1 and size.y >= MIN_PLINTH_WALL:
			kinds.append("plinth")
		if top >= MIN_CORNICE_TOP and size.y >= CORNICE_HEIGHT + CORNICE_DROP + 0.2:
			kinds.append("cornice")
		for kind: String in kinds:
			var height_key := base if kind == "plinth" else top
			var key := "%s|%d|%.2f|%.2f|%.2f|%s|%d" % [kind, int(along_x), fixed, thick, height_key if kind == "cornice" else 0.0, colour, source.material_override.get_instance_id()]
			if not runs.has(key):
				runs[key] = []
			runs[key].append({"a0": centre - length * 0.5, "a1": centre + length * 0.5, "source": source, "host": host, "base": base, "top": top, "along_x": along_x, "fixed": fixed, "thick": thick})
	for key: String in runs:
		var entries: Array = runs[key]
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.a0 < b.a0)
		var run: Dictionary = entries[0].duplicate()
		var spans: Array = []
		for index in range(1, entries.size()):
			var entry: Dictionary = entries[index]
			if entry.a0 <= run.a1 + 0.02:
				run.a1 = maxf(run.a1, entry.a1)
			else:
				spans.append(run)
				run = entry.duplicate()
		spans.append(run)
		var kind := key.get_slice("|", 0)
		for span: Dictionary in spans:
			var length: float = span.a1 - span.a0
			if length < (MIN_LENGTH if quality >= 2 else LOW_MIN_RUN):
				result.skipped += 1
				continue
			var out := PLINTH_OUT if kind == "plinth" else CORNICE_OUT
			var height := PLINTH_HEIGHT if kind == "plinth" else CORNICE_HEIGHT
			var centre_y: float = span.base + PLINTH_HEIGHT * 0.5 if kind == "plinth" else span.top - CORNICE_DROP - CORNICE_HEIGHT * 0.5
			var along: float = length + 2.0 * out
			var across: float = span.thick + 2.0 * out
			var scale_size := Vector3(along, height, across) if span.along_x else Vector3(across, height, along)
			var mid: float = (span.a0 + span.a1) * 0.5
			var at := Vector3(mid, centre_y, span.fixed) if span.along_x else Vector3(span.fixed, centre_y, mid)
			var piece := _piece(span.host, span.source, _plinth() if kind == "plinth" else _cornice(), scale_size, at, PLINTH_TINT if kind == "plinth" else CORNICE_TINT, kind.capitalize(), materials)
			holder.add_child(piece)
			if kind == "plinth":
				result.plinths += 1
				result.triangles += 10
			else:
				result.cornices += 1
				result.triangles += 12
	holder.set_meta("plinths", result.plinths)
	holder.set_meta("cornices", result.cornices)
	holder.set_meta("triangles", result.triangles)
	map_root.add_child(holder)
	return result


## Staircases are built as solid blocks of rising height side by side (citadel_kit.gd _steps): trim on them would be wrong.
## A block is a stair block when a neighbour of the same width and centre touches it along its thin side and has another height.
static func _stair_blocks(specs: Array) -> Dictionary:
	var found: Dictionary = {}
	for a: Dictionary in specs:
		var pa: Vector3 = (a.node as Node3D).position
		var sa: Vector3 = a.size
		for b: Dictionary in specs:
			if a == b:
				continue
			var pb: Vector3 = (b.node as Node3D).position
			var sb: Vector3 = b.size
			if absf(sa.y - sb.y) < 0.05:
				continue
			# Treads run along x (blocks side by side in x, same z extent) or along z.
			if absf(sa.z - sb.z) < 0.02 and absf(pa.z - pb.z) < 0.02 and absf(absf(pa.x - pb.x) - (sa.x + sb.x) * 0.5) < 0.03 and minf(sa.x, sb.x) <= 1.2:
				found[a.node] = true
				break
			if absf(sa.x - sb.x) < 0.02 and absf(pa.x - pb.x) < 0.02 and absf(absf(pa.z - pb.z) - (sa.z + sb.z) * 0.5) < 0.03 and minf(sa.z, sb.z) <= 1.2:
				found[a.node] = true
				break
	return found


## {mesh, size} for a solid, unrotated box host that draws one StandardMaterial3D box; {} for everything else.
static func wall_spec(node: Node) -> Dictionary:
	var body := node as StaticBody3D
	if body == null or not body.basis.is_equal_approx(Basis.IDENTITY) or not body.visible:
		return {}
	var shape: BoxShape3D = null
	var mesh: MeshInstance3D = null
	for part in body.get_children():
		if part is CollisionShape3D and (part as CollisionShape3D).shape is BoxShape3D:
			shape = (part as CollisionShape3D).shape
		elif part is MeshInstance3D:
			mesh = part
	if shape == null or mesh == null or not (mesh.mesh is BoxMesh) or not (mesh.material_override is StandardMaterial3D):
		return {}
	if mesh.get_script() != null or body.get_script() != null:
		return {}
	var wall_material := mesh.material_override as StandardMaterial3D
	var masonry := false
	for kind: String in MASONRY:
		if wall_material.albedo_texture != null and wall_material.albedo_texture == STYLE.texture(kind):
			masonry = true
	if not masonry:
		return {}
	var size := shape.size
	var thin := minf(size.x, size.z)
	if thin < MIN_THICK or thin > MAX_THICK or size.y < 0.6:
		return {}
	return {"mesh": mesh, "size": size}


static func _piece(host: Node3D, source: MeshInstance3D, mesh: ArrayMesh, scale_size: Vector3, at: Vector3, tint: float, kind: String, materials: Dictionary) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = "%s_%s" % [kind, host.name]
	instance.mesh = mesh
	instance.scale = scale_size
	instance.position = at
	var wall_material := source.material_override as StandardMaterial3D
	var colour := Color(clampf(wall_material.albedo_color.r * tint, 0.0, 1.0), clampf(wall_material.albedo_color.g * tint, 0.0, 1.0), clampf(wall_material.albedo_color.b * tint, 0.0, 1.0), wall_material.albedo_color.a)
	var key := "%d|%s" % [wall_material.get_instance_id(), colour.to_html()]
	var material := materials.get(key) as StandardMaterial3D
	if material == null:
		material = wall_material.duplicate() as StandardMaterial3D
		material.albedo_color = colour
		materials[key] = material
	instance.material_override = material
	instance.layers = source.layers
	instance.cast_shadow = source.cast_shadow
	return instance


## Unit box (centred, edge 1) without its bottom face: the plinth stands on the ground or on a floor.
static func _plinth() -> ArrayMesh:
	if _plinth_mesh == null:
		_plinth_mesh = _unit_box(false)
	return _plinth_mesh


## Unit box with all six faces: the cornice overhangs, so its underside is seen from below.
static func _cornice() -> ArrayMesh:
	if _cornice_mesh == null:
		_cornice_mesh = _unit_box(true)
	return _cornice_mesh


static func _unit_box(with_bottom: bool) -> ArrayMesh:
	var faces: Array = [
		[Vector3.UP, Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3.LEFT, Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3.BACK, Vector3(0, 1, 0), Vector3(1, 0, 0)],
		[Vector3.FORWARD, Vector3(1, 0, 0), Vector3(0, 1, 0)],
	]
	if with_bottom:
		faces.append([Vector3.DOWN, Vector3(0, 0, 1), Vector3(1, 0, 0)])
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for face: Array in faces:
		var n: Vector3 = face[0]
		var u: Vector3 = face[1]
		var v: Vector3 = face[2]
		var first := vertices.size()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			vertices.append((n + u * corner.x + v * corner.y) * 0.5)
			normals.append(n)
		# Godot draws clockwise triangles as front faces: wind so that the face looks along +normal whichever way u x v points.
		var flip := u.cross(v).dot(n) > 0.0
		for i in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
			indices.append(first + i)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
