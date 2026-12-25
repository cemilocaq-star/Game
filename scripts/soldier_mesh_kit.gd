extends RefCounted
## Procedural low-poly mesh kit for the soldier characters. It builds real skinned geometry (positions, smooth or
## faceted normals, one UV set into a 4x4 material atlas, tangents, four bone indices and weights per vertex) that
## is committed as ONE ArrayMesh per look, so a whole soldier is two or three draw calls instead of dozens of
## separate primitives.
##
## Everything is a lofted "tube": a centre line, an elliptical (or rounded-box, via the superellipse exponent) cross
## section per ring, optional domed or flat end caps. Boxes, helmets, limbs, straps, cones and spheres are all
## tubes, so there is a single code path to check (see tests/test_soldier_meshes.gd).
##
## Surfaces: 0 = main atlas material (PBR textures), 1 = glow (emissive trim), 2 = team colour (recoloured at
## runtime). A primitive picks its surface from its material id.

const GLOW := 14
const TEAM := 15
## Atlas material cells, row-major in a 4x4 grid (see soldier_textures.gd for what each one looks like).
enum Cell { CLOTH, PANTS, ARMOR, RUBBER, GLOVE, SKIN, METAL, WEBBING, SHELL, LENS, TRIM, CANVAS, DARK, HAIR }
const GRID := 4
## Gutter per cell edge in UV units (8 px of the 512 px atlas). The gutter holds the wrapped copy of the cell's
## pattern, so the inner square tiles seamlessly and mip filtering never pulls a neighbour's colour in.
const UV_INSET := 8.0 / 512.0
## Metres of surface covered by one whole cell. UVs follow the real size of a part, so the pattern has the same
## scale on a headset cup as on a torso (parts used to get the whole cell each, which squeezed the pattern on
## small tubes into bands).
const TILE := 0.45

## Local-to-model transform applied to everything built while it is set (the head is built in its own frame and
## scaled; mirrored limbs use a negative X scale).
var frame := Transform3D.IDENTITY

## Level of detail of the mesh being built: 0 = everything; 1 = fewer ring segments and no small straps/buckles;
## 2 = silhouette (even fewer segments, only gear bigger than a pouch). The team and glow trims and the base body
## are never dropped, so every level keeps the same colours and proportions.
var lod := 0
const LOD1_MIN_RADIUS := 0.035
const LOD2_MIN_RADIUS := 0.07
## Gear that defines the silhouette (hands, feet, head gear, torso kit) stays in every level whatever its size.
const LOD_KEEP := ["Fist", "Thumb", "Boot", "Shoe", "Sole", "Helmet", "Carrier", "PlateFront", "Backpack", "Collar"]

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var i := PackedInt32Array()


var _surfaces: Array[Surf] = []
## One entry per primitive: {name, group ("body" | "gear"), surface, first, count, shell (the vertices before the end caps), mat}
var parts: Array = []
## Analytic description of each body tube in model space, for the clearance tests.
var body_tubes: Array = []


func _init() -> void:
	for k in 3:
		_surfaces.append(Surf.new())


# -- skin weights --------------------------------------------------------------------------------------

## A weight function that puts the whole vertex on one bone.
static func w_bone(bone: int) -> Callable:
	return func(_p: Vector3) -> Array: return [Vector2(bone, 1.0)]


## Weights for a limb or the spine: `bones[k]` owns the stretch of the chain before `joints[k]` (model-space
## positions of the transitions, in order), blended with the next bone over +-`blend` metres along the chain.
## The weights always sum to one.
static func w_chain(bones: Array, joints: Array, start: Vector3, blend: float) -> Callable:
	var axis: Vector3 = ((joints[joints.size() - 1] as Vector3) - start).normalized()
	var cuts: Array[float] = []
	for joint: Vector3 in joints:
		cuts.append((joint - start).dot(axis))
	return func(p: Vector3) -> Array:
		var s := (p - start).dot(axis)
		var result: Array = []
		var previous_up := 1.0
		for k in bones.size():
			var up := 0.0
			if k < cuts.size():
				up = smoothstep(cuts[k] - blend, cuts[k] + blend, s)
			var weight := previous_up - up
			# `previous_up` is the fraction already handed over to earlier bones' successors.
			if weight > 0.002:
				result.append(Vector2(bones[k], weight))
			previous_up = up
		return result


# -- primitives ----------------------------------------------------------------------------------------

static func _super(angle: float, exponent: float) -> Vector2:
	var c := cos(angle)
	var s := sin(angle)
	if absf(exponent - 2.0) < 0.01:
		return Vector2(c, s)
	var e := 2.0 / exponent
	return Vector2(signf(c) * pow(absf(c), e), signf(s) * pow(absf(s), e))


func _cell_rect(mat: int) -> Rect2:
	var col := mat % GRID
	var row := mat / GRID
	var size := 1.0 / GRID
	return Rect2(col * size + UV_INSET, row * size + UV_INSET, size - 2.0 * UV_INSET, size - 2.0 * UV_INSET)


func _surface_index(mat: int) -> int:
	if mat == GLOW:
		return 1
	if mat == TEAM:
		return 2
	return 0


## Rings are added in front of / behind the first / last ring so the tube ends in a rounded dome.
static func _dome(c: PackedVector3Array, a: PackedFloat32Array, b: PackedFloat32Array, at_start: bool) -> void:
	var edge := 0 if at_start else c.size() - 1
	var inner := 1 if at_start else c.size() - 2
	var edge_position := c[edge]
	var direction := (c[edge] - c[inner]).normalized()
	var reach := (a[edge] + b[edge]) * 0.5 * 0.85
	var added := 0
	for angle in [32.0, 62.0, 84.0]:
		var phi := deg_to_rad(angle)
		var centre := edge_position + direction * reach * sin(phi)
		var scale_ring := cos(phi)
		if at_start:
			c.insert(0, centre)
			a.insert(0, a[edge + added] * scale_ring)
			b.insert(0, b[edge + added] * scale_ring)
			added += 1
		else:
			c.append(centre)
			a.append(a[edge] * scale_ring)
			b.append(b[edge] * scale_ring)


## The workhorse. `o` keys: mat (Cell / GLOW / TEAM), bind (bone id or Callable from w_bone / w_chain),
## seg (ring segments, 10), n (superellipse exponent, 2 = ellipse, 4+ = rounded box), fwd (direction of the `ra`
## axis, default +Z), cap0 / cap1 ("flat" | "dome" | "none"), flat (faceted normals), name, body (true for the
## base body, which the clearance tests treat as the thing gear must not sink into).
func tube(centers: PackedVector3Array, ra: PackedFloat32Array, rb: PackedFloat32Array, o: Dictionary = {}) -> void:
	var seg: int = o.get("seg", 10)
	if lod > 0:
		var reach := 0.0
		for k in range(ra.size()):
			reach = maxf(reach, maxf(ra[k], rb[k]))
		var protected: bool = bool(o.get("body", false)) or int(o.get("mat", Cell.CLOTH)) == TEAM or int(o.get("mat", Cell.CLOTH)) == GLOW or LOD_KEEP.has(String(o.get("name", "")))
		if not protected and reach < (LOD1_MIN_RADIUS if lod == 1 else LOD2_MIN_RADIUS):
			return
		seg = clampi(roundi(float(seg) * (0.6 if lod == 1 else 0.5)), 5, seg)
	var exponent: float = o.get("n", 2.0)
	var fwd: Vector3 = o.get("fwd", Vector3(0, 0, 1))
	var mat: int = o.get("mat", Cell.CLOTH)
	var bind: Variant = o.get("bind", 0)
	var cap0: String = o.get("cap0", "flat")
	var cap1: String = o.get("cap1", "flat")
	var flat: bool = o.get("flat", false)
	var is_body: bool = o.get("body", false)
	var c := centers.duplicate()
	var a := ra.duplicate()
	var b := rb.duplicate()
	if cap0 == "dome":
		_dome(c, a, b, true)
		cap0 = "flat"
	if cap1 == "dome":
		_dome(c, a, b, false)
		cap1 = "flat"
	var rings := c.size()
	var surface_id := _surface_index(mat)
	var surface: Surf = _surfaces[surface_id]
	var rect := _cell_rect(mat)

	# Ring points in model space.
	var points: Array = []
	var ring_centers_model: Array[Vector3] = []
	var tangent_model: Array[Vector3] = []
	var axis_a_model: Array[Vector3] = []
	var axis_b_model: Array[Vector3] = []
	for i in rings:
		var t: Vector3 = (c[mini(i + 1, rings - 1)] - c[maxi(i - 1, 0)]).normalized()
		var axis_a := fwd - t * fwd.dot(t)
		if axis_a.length() < 0.001:
			axis_a = Vector3.UP - t * Vector3.UP.dot(t)
		axis_a = axis_a.normalized()
		var axis_b := t.cross(axis_a).normalized()
		var row := PackedVector3Array()
		for j in seg:
			var uv_angle := TAU * float(j) / float(seg)
			var sc := _super(uv_angle, exponent)
			row.append(frame * (c[i] + axis_a * (a[i] * sc.x) + axis_b * (b[i] * sc.y)))
		points.append(row)
		ring_centers_model.append(frame * c[i])
		tangent_model.append((frame.basis * t).normalized())
		axis_a_model.append((frame.basis * axis_a).normalized())
		axis_b_model.append((frame.basis * axis_b).normalized())

	# Orientation: which index order faces outwards. Godot draws clockwise triangles as front faces.
	var widest := 0
	for i in rings:
		if a[i] + b[i] > a[widest] + b[widest]:
			widest = i
	var probe_i := mini(widest, rings - 2)
	var p00: Vector3 = (points[probe_i] as PackedVector3Array)[0]
	var p10: Vector3 = (points[probe_i + 1] as PackedVector3Array)[0]
	var p01: Vector3 = (points[probe_i] as PackedVector3Array)[1]
	var geometric := (p10 - p00).cross(p01 - p00)
	var outward := p00 - ring_centers_model[probe_i]
	# Remove the along-the-axis part, so a ring that is nearly a point still gives a usable direction.
	outward -= tangent_model[probe_i] * outward.dot(tangent_model[probe_i])
	var ccw_from_outside := geometric.dot(outward) > 0.0
	var smooth_normals := PackedVector3Array()
	var columns := _u_columns(points, seg)
	var strips := _v_strips(points, seg)
	# The strips may hold rings added at a tile boundary, so the grid is walked through them.
	var rows: Array = []
	var strip_ranges: Array = []
	for strip: Dictionary in strips:
		var first_row := rows.size()
		if not rows.is_empty():
			first_row -= 1
		for k in range(0 if rows.is_empty() else 1, (strip.rows as Array).size()):
			rows.append(strip.rows[k])
		strip_ranges.append([first_row, rows.size() - 1])
	if not flat:
		# Area-weighted vertex normals over the grid, with the seam wrapped (one flat array: ring * seg + column).
		smooth_normals.resize(rows.size() * seg)
		for i in rows.size() - 1:
			var row0: PackedVector3Array = rows[i]
			var row1: PackedVector3Array = rows[i + 1]
			for j in seg:
				var j2 := (j + 1) % seg
				var q00 := row0[j]
				var q01 := row0[j2]
				var q10 := row1[j]
				var q11 := row1[j2]
				var face_a := (q10 - q00).cross(q01 - q00)
				var face_b := (q10 - q01).cross(q11 - q01)
				var face := face_a + face_b
				if not ccw_from_outside:
					face = -face
				smooth_normals[i * seg + j] += face
				smooth_normals[i * seg + j2] += face
				smooth_normals[(i + 1) * seg + j] += face
				smooth_normals[(i + 1) * seg + j2] += face

	var first_vertex: int = surface.v.size()
	for strip_index in strips.size():
		var strip: Dictionary = strips[strip_index]
		var first_row: int = strip_ranges[strip_index][0]
		var last_row: int = strip_ranges[strip_index][1]
		var v_values: PackedFloat32Array = strip.v
		for block: Dictionary in columns:
			var from: int = block.from
			var to: int = block.to
			# One grid of its own per tile block: the vertices on a tile boundary exist twice, with u / v 1 and 0.
			var grid_index: Array = []
			if not flat:
				for i in range(first_row, last_row + 1):
					var row_ids := PackedInt32Array()
					for j in range(from, to + 1):
						var p: Vector3 = (rows[i] as PackedVector3Array)[j % seg]
						var uv := rect.position + rect.size * Vector2(float(block.span) * float(j - from) / float(to - from), v_values[i - first_row])
						row_ids.append(_vertex(surface, p, smooth_normals[i * seg + (j % seg)].normalized(), uv, bind, mat))
					grid_index.append(row_ids)
				for r in last_row - first_row:
					var ids0: PackedInt32Array = grid_index[r]
					var ids1: PackedInt32Array = grid_index[r + 1]
					for c_index in to - from:
						if _is_degenerate(surface, ids0[c_index], ids0[c_index + 1], ids1[c_index]) and _is_degenerate(surface, ids0[c_index + 1], ids1[c_index + 1], ids1[c_index]):
							continue
						_triangle(surface, ids0[c_index], ids1[c_index], ids0[c_index + 1], ccw_from_outside)
						_triangle(surface, ids0[c_index + 1], ids1[c_index], ids1[c_index + 1], ccw_from_outside)
				continue
			# Faceted: every triangle gets its own vertices and its face normal.
			for i in range(first_row, last_row):
				for j in range(from, to):
					var quad := [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]
					for tri in [[0, 1, 2], [0, 2, 3]]:
						var verts: Array[Vector3] = []
						for k: int in tri:
							verts.append((rows[quad[k][0]] as PackedVector3Array)[quad[k][1] % seg])
						var normal := (verts[1] - verts[0]).cross(verts[2] - verts[0])
						if not ccw_from_outside:
							normal = -normal
						if normal.length() < 1e-9:
							continue
						normal = normal.normalized()
						var ids: Array[int] = []
						for k: int in tri:
							var uv := rect.position + rect.size * Vector2(float(block.span) * float(quad[k][1] - from) / float(to - from), v_values[int(quad[k][0]) - first_row])
							ids.append(_vertex(surface, (rows[quad[k][0]] as PackedVector3Array)[quad[k][1] % seg], normal, uv, bind, mat))
						_triangle(surface, ids[0], ids[1], ids[2], ccw_from_outside)

	var shell_end: int = surface.v.size()
	# End caps: a fan around the ring centre, with a flat normal along the tube axis.
	for end in 2:
		var cap: String = cap0 if end == 0 else cap1
		if cap == "none":
			continue
		var ring := 0 if end == 0 else rings - 1
		var outward_axis := (-tangent_model[ring]) if end == 0 else tangent_model[ring]
		var row: PackedVector3Array = points[ring]
		var centre_id := _vertex(surface, ring_centers_model[ring], outward_axis, rect.position + rect.size * 0.5, bind, mat)
		var ids := PackedInt32Array()
		for j in seg:
			# Flat projection at the same scale as the shell, so a plate or pouch front is not distorted.
			var local := row[j] - ring_centers_model[ring]
			var flat_uv := Vector2(0.5, 0.5) + Vector2(local.dot(axis_b_model[ring]), local.dot(axis_a_model[ring])) / TILE
			ids.append(_vertex(surface, row[j], outward_axis, rect.position + rect.size * flat_uv.clamp(Vector2.ZERO, Vector2.ONE), bind, mat))
		for j in seg:
			var tri_ccw := _cap_ccw(ring_centers_model[ring], row[j], row[(j + 1) % seg], outward_axis)
			_triangle(surface, centre_id, ids[j], ids[(j + 1) % seg], tri_ccw)

	var count: int = surface.v.size() - first_vertex
	parts.append({"name": String(o.get("name", "part")), "group": "body" if is_body else "gear", "surface": surface_id,
		"first": first_vertex, "count": count, "shell": shell_end - first_vertex, "mat": mat})
	if is_body:
		var scale_factor := frame.basis.get_scale().abs().y
		var model_centers := PackedVector3Array()
		for i in rings:
			model_centers.append(ring_centers_model[i])
		var model_a := PackedFloat32Array()
		var model_b := PackedFloat32Array()
		for i in rings:
			model_a.append(a[i] * scale_factor)
			model_b.append(b[i] * scale_factor)
		body_tubes.append({"name": String(o.get("name", "part")), "c": model_centers, "a": model_a, "b": model_b, "n": exponent,
			"fwd": (frame.basis * fwd).normalized()})


## Splits the ring of a tube into tile blocks: [{from, to, span}] in segment columns; u runs 0..span in each.
static func _u_columns(points: Array, seg: int) -> Array:
	var widest := 0.0
	for row: PackedVector3Array in points:
		var length := 0.0
		for j in seg:
			length += row[j].distance_to(row[(j + 1) % seg])
		widest = maxf(widest, length)
	var count := clampi(roundi(widest / TILE), 1, seg / 2)
	var span := minf(widest / TILE, 1.0) if count == 1 else 1.0
	var blocks: Array = []
	for m in count:
		blocks.append({"from": roundi(float(m * seg) / float(count)), "to": roundi(float((m + 1) * seg) / float(count)), "span": span})
	return blocks


## Splits the length of a tube into tile strips: [{rows, v}]. Where a boundary falls between two rings, a ring is
## interpolated there (it lies on the existing surface), so the shape does not change.
static func _v_strips(points: Array, seg: int) -> Array:
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, points.size()):
		var step := 0.0
		for j in seg:
			step += (points[i] as PackedVector3Array)[j].distance_to((points[i - 1] as PackedVector3Array)[j])
		lengths.append(lengths[i - 1] + step / float(seg))
	var total := lengths[lengths.size() - 1]
	var count := maxi(roundi(total / TILE), 1)
	var tile := total / float(count)
	var rows: Array = [points[0]]
	var row_lengths := PackedFloat32Array([0.0])
	var ends: Array[int] = []
	var boundary := 1
	for i in range(1, points.size()):
		while boundary < count and lengths[i] > tile * float(boundary) + tile * 0.15:
			var at := tile * float(boundary)
			# An earlier ring close to the boundary already serves as it.
			if absf(row_lengths[row_lengths.size() - 1] - at) > tile * 0.15:
				var t := clampf((at - lengths[i - 1]) / maxf(lengths[i] - lengths[i - 1], 0.00001), 0.0, 1.0)
				var middle := PackedVector3Array()
				for j in seg:
					middle.append((points[i - 1] as PackedVector3Array)[j].lerp((points[i] as PackedVector3Array)[j], t))
				rows.append(middle)
				row_lengths.append(at)
			ends.append(rows.size() - 1)
			boundary += 1
		rows.append(points[i])
		row_lengths.append(lengths[i])
	ends.append(rows.size() - 1)
	var strips: Array = []
	var first := 0
	var span := minf(total / TILE, 1.0) if count == 1 else 1.0
	for end: int in ends:
		if end <= first:
			continue
		var strip_rows: Array = []
		var v := PackedFloat32Array()
		var length := maxf(row_lengths[end] - row_lengths[first], 0.00001)
		for k in range(first, end + 1):
			strip_rows.append(rows[k])
			v.append(span * (row_lengths[k] - row_lengths[first]) / length)
		strips.append({"rows": strip_rows, "v": v})
		first = end
	return strips


func _cap_ccw(centre: Vector3, p0: Vector3, p1: Vector3, outward_axis: Vector3) -> bool:
	return (p0 - centre).cross(p1 - centre).dot(outward_axis) > 0.0


func _is_degenerate(surface: Surf, i0: int, i1: int, i2: int) -> bool:
	var v: PackedVector3Array = surface.v
	return (v[i1] - v[i0]).cross(v[i2] - v[i0]).length_squared() < 1e-12


func _vertex(surface: Surf, position: Vector3, normal: Vector3, uv: Vector2, bind: Variant, mat: int) -> int:
	var index: int = surface.v.size()
	surface.v.append(position)
	surface.n.append(normal)
	if mat == GLOW or mat == TEAM:
		uv = Vector2(0.5, 0.5)
	surface.uv.append(uv)
	var pairs: Array
	if bind is Callable:
		pairs = (bind as Callable).call(position)
	else:
		pairs = [Vector2(int(bind), 1.0)]
	# Keep the four strongest influences, normalised.
	pairs.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.y > y.y)
	var total := 0.0
	for k in mini(4, pairs.size()):
		total += (pairs[k] as Vector2).y
	if total <= 0.0:
		pairs = [Vector2(0, 1.0)]
		total = 1.0
	for k in 4:
		if k < pairs.size():
			surface.b.append(int((pairs[k] as Vector2).x))
			surface.w.append((pairs[k] as Vector2).y / total)
		else:
			surface.b.append(0)
			surface.w.append(0.0)
	return index


## `ccw_from_outside` says the (a, b, c) order is counter-clockwise seen from outside; Godot wants clockwise.
func _triangle(surface: Surf, a: int, b: int, c: int, ccw_from_outside: bool) -> void:
	if ccw_from_outside:
		surface.i.append(a)
		surface.i.append(c)
		surface.i.append(b)
	else:
		surface.i.append(a)
		surface.i.append(b)
		surface.i.append(c)


# -- convenience shapes --------------------------------------------------------------------------------

## A rounded (superellipse) box centred on `centre`, sized `size`, turned by `rot`, ends chamfered.
## o: the tube keys plus `bevel` (fraction of the half size, default 0.35) and `taper` (end scale, default 1).
func box(centre: Vector3, size: Vector3, rot: Basis, o: Dictionary = {}) -> void:
	var half := size * 0.5
	var bevel: float = o.get("bevel", 0.35)
	var inset := minf(minf(half.x, half.y) * bevel, half.z * 0.45)
	var taper: float = o.get("taper", 1.0)
	var axis := rot.z
	var settings := o.duplicate()
	settings["fwd"] = rot.x
	settings["n"] = o.get("n", 5.0)
	var centers := PackedVector3Array([centre - axis * half.z, centre - axis * (half.z - inset), centre + axis * (half.z - inset), centre + axis * half.z])
	var ends := 0.80
	var ra := PackedFloat32Array([half.x * ends, half.x, half.x * taper, half.x * taper * ends])
	var rb := PackedFloat32Array([half.y * ends, half.y, half.y * taper, half.y * taper * ends])
	tube(centers, ra, rb, settings)


## An ellipsoid: radii (x = side, y = along `axis`, z = front), poles on the axis.
func ellipsoid(centre: Vector3, radii: Vector3, o: Dictionary = {}) -> void:
	var rings: int = o.get("rings", 6)
	var axis: Vector3 = o.get("axis", Vector3.UP)
	var settings := o.duplicate()
	settings["cap0"] = "none"
	settings["cap1"] = "none"
	var centers := PackedVector3Array()
	var ra := PackedFloat32Array()
	var rb := PackedFloat32Array()
	for k in rings + 1:
		var phi := -PI * 0.5 + PI * float(k) / float(rings)
		centers.append(centre + axis * (radii.y * sin(phi)))
		ra.append(maxf(radii.z * cos(phi), 0.0004))
		rb.append(maxf(radii.x * cos(phi), 0.0004))
	tube(centers, ra, rb, settings)


## A cone or truncated cone from `from` (radius r0) to `to` (radius r1), round section.
func cone(from: Vector3, to: Vector3, r0: float, r1: float, o: Dictionary = {}) -> void:
	tube(PackedVector3Array([from, to]), PackedFloat32Array([r0, r1]), PackedFloat32Array([r0, r1]), o)


## A flat strap / ribbon along a path: `width` across, `thickness` along `normal_hint`.
func ribbon(path: PackedVector3Array, width: float, thickness: float, normal_hint: Vector3, o: Dictionary = {}) -> void:
	var ra := PackedFloat32Array()
	var rb := PackedFloat32Array()
	for k in path.size():
		ra.append(thickness * 0.5)
		rb.append(width * 0.5)
	var settings := o.duplicate()
	settings["fwd"] = normal_hint
	settings["n"] = o.get("n", 4.0)
	tube(path, ra, rb, settings)


# -- output --------------------------------------------------------------------------------------------

## Commits the surfaces that have geometry. Returns {mesh, kinds}: `kinds[i]` is the surface kind (0 main, 1 glow,
## 2 team) of the mesh's surface i.
func finish() -> Dictionary:
	var mesh := ArrayMesh.new()
	var kinds: Array[int] = []
	for kind in 3:
		var surface: Surf = _surfaces[kind]
		if surface.v.is_empty():
			continue
		var tool := SurfaceTool.new()
		tool.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var vertices: PackedVector3Array = surface.v
		for k in vertices.size():
			tool.set_normal(surface.n[k])
			tool.set_uv(surface.uv[k])
			tool.set_bones(PackedInt32Array([surface.b[k * 4], surface.b[k * 4 + 1], surface.b[k * 4 + 2], surface.b[k * 4 + 3]]))
			tool.set_weights(PackedFloat32Array([surface.w[k * 4], surface.w[k * 4 + 1], surface.w[k * 4 + 2], surface.w[k * 4 + 3]]))
			tool.add_vertex(vertices[k])
		for index: int in surface.i:
			tool.add_index(index)
		if kind == 0:
			tool.generate_tangents()
		tool.commit(mesh)
		kinds.append(kind)
	return {"mesh": mesh, "kinds": kinds}


func triangle_count() -> int:
	var total := 0
	for surface: Surf in _surfaces:
		total += surface.i.size() / 3
	return total


func vertex_count() -> int:
	var total := 0
	for surface: Surf in _surfaces:
		total += surface.v.size()
	return total


## Distance of `p` outside (> 1) or inside (< 1) a body tube, in "superellipse units" (1 = on the surface), or
## INF when `p` is beyond either end of the tube. Used by the clearance tests.
static func tube_metric(tube_data: Dictionary, p: Vector3) -> float:
	var c: PackedVector3Array = tube_data.c
	var best := INF
	for i in c.size() - 1:
		var segment := c[i + 1] - c[i]
		var length_sq := segment.length_squared()
		if length_sq < 1e-12:
			continue
		var t := (p - c[i]).dot(segment) / length_sq
		if t < 0.0 or t > 1.0:
			continue
		var centre := c[i] + segment * t
		var axis := segment / sqrt(length_sq)
		var axis_a: Vector3 = (tube_data.fwd as Vector3) - axis * (tube_data.fwd as Vector3).dot(axis)
		if axis_a.length() < 0.001:
			axis_a = Vector3.UP - axis * Vector3.UP.dot(axis)
		axis_a = axis_a.normalized()
		var axis_b := axis.cross(axis_a).normalized()
		var radius_a := lerpf((tube_data.a as PackedFloat32Array)[i], (tube_data.a as PackedFloat32Array)[i + 1], t)
		var radius_b := lerpf((tube_data.b as PackedFloat32Array)[i], (tube_data.b as PackedFloat32Array)[i + 1], t)
		if radius_a < 0.001 or radius_b < 0.001:
			continue
		var local := p - centre
		var exponent: float = tube_data.n
		var metric := pow(pow(absf(local.dot(axis_a) / radius_a), exponent) + pow(absf(local.dot(axis_b) / radius_b), exponent), 1.0 / exponent)
		best = minf(best, metric)
	return best
