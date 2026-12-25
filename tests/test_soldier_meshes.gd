extends SceneTree
## The six soldier characters are real skinned meshes: this checks the geometry itself (normals, UVs inside their
## atlas cell, tangents, skin weights, winding, budgets), that the looks are different bodies and not recolours
## (silhouette profile, unique parts, textures), that gear does not sink into the body, that the skin holds up
## in the animations (edge stretch, forearms staying out of the torso), that the face parts sit in front of
## the skin and headgear (not buried), and that the PBR texture files exist and carry real material data.
##
##   godot --headless --path . --script tests/test_soldier_meshes.gd

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const SOLDIER := preload("res://scripts/soldier_builder.gd")
const KIT := preload("res://scripts/soldier_mesh_kit.gd")
const TEXTURES := preload("res://scripts/soldier_textures.gd")

const MAX_TRIANGLES := 6500
const MAX_VERTICES := 5000
const MAX_SURFACES := 3
## Gear must emerge from the body tubes (metric 1.0 = on the surface): its farthest vertex at least this far out, and
## at least this share of its shell outside.
const MIN_GEAR_EMERGENCE := 1.04
const MIN_GEAR_OUTSIDE := 0.3
## Clips and sample times for the skin checks.
const CLIPS := {"Idle": [0.0, 0.5], "Running_A": [0.0, 0.2, 0.4, 0.6], "2H_Ranged_Aiming": [0.0, 0.4], "2H_Ranged_Reload": [0.3, 0.8],
	"Jump_Idle": [0.2], "Death_A": [0.5, 1.2], "Cheer": [0.5], "Throw": [0.4], "Sit_Floor_Idle": [0.3]}
const MIN_EDGE_RATIO := 0.4
const MAX_EDGE_RATIO := 2.6
const MIN_FOREARM_CLEARANCE := 0.88

var failures: Array[String] = []
var checks := 0


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		print("FAIL: ", message)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var avatars := {}
	var profiles := {}
	for outfit: String in SOLDIER.OUTFIT_LOOKS:
		var look: String = SOLDIER.OUTFIT_LOOKS[outfit]
		var avatar := AVATAR.new()
		root.add_child(avatar)
		_check(avatar.build(outfit, Color.RED), "%s builds" % look)
		avatars[look] = avatar
	for look: String in SOLDIER.LOOKS:
		var avatar = avatars[look]
		var skeleton: Skeleton3D = avatar.skeleton
		var data := SOLDIER.mesh_data(skeleton, look)
		profiles[look] = _geometry(look, skeleton, data)
		_clearance(look, data)
		_face(look, avatar, data)
		await _animation(look, avatar, data)
	_distinct(profiles)
	_textures()
	print("%d mesh checks" % checks)
	if failures.is_empty():
		print("PASS: six skinned soldier meshes: valid geometry, distinct bodies, clear gear, stable skin, visible faces, PBR textures")
		quit(0)
	else:
		print("FAIL: %d of %d soldier mesh checks" % [failures.size(), checks])
		quit(1)


# -- geometry ------------------------------------------------------------------------------------------

func _geometry(look: String, skeleton: Skeleton3D, data: Dictionary) -> Dictionary:
	var mesh: ArrayMesh = data.mesh
	var kinds: Array = data.kinds
	var bone_count := skeleton.get_bone_count()
	_check(mesh.get_surface_count() >= 2 and mesh.get_surface_count() <= MAX_SURFACES, "%s has %d surfaces (2..%d)" % [look, mesh.get_surface_count(), MAX_SURFACES])
	_check(int(data.triangles) <= MAX_TRIANGLES and int(data.vertices) <= MAX_VERTICES, "%s is inside the budget: %d triangles, %d vertices" % [look, data.triangles, data.vertices])
	var bad_normals := 0
	var bad_weights := 0
	var bad_bones := 0
	var bad_uv := 0
	var non_finite := 0
	var inverted := 0
	var degenerate := 0
	var triangles_total := 0
	var min_y := INF
	var max_y := -INF
	var bands := {}
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kind := int(kinds[surface])
		_check(normals.size() == vertices.size() and uvs.size() == vertices.size(), "%s surface %d has a normal and a UV per vertex" % [look, surface])
		_check(bones.size() == vertices.size() * 4 and weights.size() == vertices.size() * 4, "%s surface %d has four bone indices and weights per vertex" % [look, surface])
		_check(indices.size() % 3 == 0 and indices.size() > 0, "%s surface %d is an indexed triangle list" % [look, surface])
		if kind == 0:
			var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
			_check(tangents.size() == vertices.size() * 4, "%s main surface has tangents for the normal map" % look)
		for k in vertices.size():
			var p := vertices[k]
			if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)):
				non_finite += 1
				continue
			min_y = minf(min_y, p.y)
			max_y = maxf(max_y, p.y)
			var band := int(floorf(p.y * 10.0))
			var extent: Vector3 = bands.get(band, Vector3.ZERO)
			bands[band] = Vector3(maxf(extent.x, absf(p.x)), maxf(extent.y, p.z), minf(extent.z, p.z))
			if absf(normals[k].length() - 1.0) > 0.03:
				bad_normals += 1
			var total := 0.0
			for w in 4:
				var weight := weights[k * 4 + w]
				total += weight
				if weight < -0.0001:
					bad_weights += 1
				if weight > 0.0 and (bones[k * 4 + w] < 0 or bones[k * 4 + w] >= bone_count):
					bad_bones += 1
			if absf(total - 1.0) > 0.002:
				bad_weights += 1
		for t in range(0, indices.size(), 3):
			var a := indices[t]
			var b := indices[t + 1]
			var c := indices[t + 2]
			if a >= vertices.size() or b >= vertices.size() or c >= vertices.size():
				non_finite += 1
				continue
			triangles_total += 1
			var geometric := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
			if geometric.length() < 1e-8:
				degenerate += 1
				continue
			# Godot draws clockwise triangles: the cross product points INTO the solid, against the normals.
			if geometric.dot(normals[a] + normals[b] + normals[c]) > 0.0:
				inverted += 1
	for part: Dictionary in data.parts:
		if int(part.surface) != 0:
			continue
		var uvs_main: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var col := int(part.mat) % KIT.GRID
		var row := int(part.mat) / KIT.GRID
		var cell := 1.0 / KIT.GRID
		var low := Vector2(col * cell + KIT.UV_INSET - 0.0002, row * cell + KIT.UV_INSET - 0.0002)
		var high := Vector2((col + 1) * cell - KIT.UV_INSET + 0.0002, (row + 1) * cell - KIT.UV_INSET + 0.0002)
		for k in range(int(part.first), int(part.first) + int(part.count)):
			var uv := uvs_main[k]
			if uv.x < low.x or uv.y < low.y or uv.x > high.x or uv.y > high.y:
				bad_uv += 1
	_check(non_finite == 0, "%s has only finite positions and valid indices" % look)
	_check(bad_normals == 0, "%s normals are unit length (%d bad)" % [look, bad_normals])
	_check(bad_weights == 0 and bad_bones == 0, "%s skin weights sum to 1 on valid bones (%d bad weights, %d bad bones)" % [look, bad_weights, bad_bones])
	_check(bad_uv == 0, "%s UVs stay inside their atlas cell (%d outside)" % [look, bad_uv])
	_check(float(inverted) / float(maxi(triangles_total, 1)) < 0.005, "%s triangles face outward (%d of %d inverted)" % [look, inverted, triangles_total])
	_check(float(degenerate) / float(maxi(triangles_total, 1)) < 0.03, "%s has few degenerate triangles (%d of %d)" % [look, degenerate, triangles_total])
	_check(min_y > -0.05 and min_y < 0.05, "%s stands on the floor (lowest point %.3f)" % [look, min_y])
	var profile := PackedFloat32Array()
	for band in range(0, 18):
		var extent: Vector3 = bands.get(band, Vector3.ZERO)
		profile.append(extent.x)
		profile.append(extent.y - extent.z)
	print("%s: %d triangles, %d vertices, %d surfaces, %d parts, height %.2f" % [look, data.triangles, data.vertices, mesh.get_surface_count(), (data.parts as Array).size(), max_y])
	return {"profile": profile, "parts": data.parts, "height": max_y}


# -- gear clearance ------------------------------------------------------------------------------------

func _clearance(look: String, data: Dictionary) -> void:
	var mesh: ArrayMesh = data.mesh
	var tubes: Array = data.body_tubes
	var cache := {}
	var kinds: Array = data.kinds
	for surface in mesh.get_surface_count():
		# Parts name their surface by kind (0 main, 1 glow, 2 team); a look without glow has no glow surface.
		cache[int(kinds[surface])] = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	var buried: Array[String] = []
	var worst := 10.0
	for part: Dictionary in data.parts:
		if part.group != "gear":
			continue
		var vertices: PackedVector3Array = cache[int(part.surface)]
		var highest := 0.0
		var outside := 0
		var total := 0
		# Only the outer shell is looked at: the closing discs at the ends of a shell that wraps the body (helmet rim,
		# hood opening, pad underside) lie inside it by design and are never visible.
		for k in range(int(part.first), int(part.first) + int(part.shell)):
			var lowest := 10.0
			for tube_data: Dictionary in tubes:
				lowest = minf(lowest, KIT.tube_metric(tube_data, vertices[k]))
			highest = maxf(highest, minf(lowest, 5.0))
			total += 1
			if lowest >= 0.97:
				outside += 1
		var fraction_outside := float(outside) / float(maxi(total, 1))
		worst = minf(worst, highest)
		# A gear part must emerge from the body (some of it clearly outside) and not be mostly buried.
		if highest < MIN_GEAR_EMERGENCE or fraction_outside < MIN_GEAR_OUTSIDE:
			buried.append("%s (outside %.0f%%, reach %.2f)" % [part.name, fraction_outside * 100.0, highest])
	_check(buried.is_empty(), "%s: every gear part shows outside the body, none is buried: %s" % [look, ", ".join(buried)])


# -- face ----------------------------------------------------------------------------------------------

func _face(look: String, avatar: Node3D, data: Dictionary) -> void:
	var skeleton: Skeleton3D = avatar.skeleton
	var style: Dictionary = SOLDIER.STYLES[look]
	var head := skeleton.find_bone("head")
	var origin := skeleton.get_bone_global_rest(head).origin
	var head_scale := float(style.head)
	var scaler := skeleton.get_node_or_null("%s%s/%s" % [SOLDIER.ATTACH_PREFIX, "head", SOLDIER.HEAD_SCALE_NODE]) as Node3D
	_check(scaler != null and is_equal_approx(scaler.scale.x, head_scale), "%s face parts hang under a head scale node carrying the head size" % look)
	for part_name in ["FaceEyeL", "FaceEyeR", "FaceBrowL", "FaceBrowR", "FacePupilL", "FaceLidUpL", "FaceXL"]:
		_check(skeleton.find_child(part_name, true, false) != null, "%s has %s" % [look, part_name])
	var faces: PackedVector3Array = (data.mesh as ArrayMesh).get_faces()
	# The winding was verified above (clockwise from outside), so the outward normal of a triangle is minus its
	# cross product; a ray that first meets a triangle from behind starts inside a solid.
	var forward := Vector3(0, 0, 1)
	# Calibration against the skin of the head alone (goggle frames and visors sit partly inside it by design).
	var skull := _first_hit(_part_faces(data, "Head"), origin + Vector3(0.004, head_scale * 0.12, 0), forward)
	_check(not skull.is_empty() and float(skull.facing) > 0.0, "%s: a ray out of the skull meets the skin from the inside (calibration)" % look)
	var eye_z: float = SOLDIER.FACE_EYE_Z[look]
	var brow_z: float = SOLDIER.FACE_BROW_Z[look]
	var probes := {
		"left eye": Vector3(0.046, SOLDIER.FACE_EYE_Y, eye_z), "right eye": Vector3(-0.046, SOLDIER.FACE_EYE_Y, eye_z),
		"left brow": Vector3(0.046, SOLDIER.FACE_BROW_Y, brow_z + 0.006), "right brow": Vector3(-0.046, SOLDIER.FACE_BROW_Y, brow_z + 0.006),
	}
	if not bool(AVATAR.FACE.personality(look).mask):
		probes["mouth"] = Vector3(0.0, 0.07, 0.113)
	for label: String in probes:
		var point := origin + (probes[label] as Vector3) * head_scale
		var hit := _first_hit(faces, point, forward)
		var buried: bool = not hit.is_empty() and float(hit.facing) > 0.0
		_check(not buried, "%s %s is in front of the skin and headgear, not buried" % [look, label])


## The triangles of one named part of the main surface.
func _part_faces(data: Dictionary, part_name: String) -> PackedVector3Array:
	var mesh: ArrayMesh = data.mesh
	var kinds: Array = data.kinds
	var out := PackedVector3Array()
	for part: Dictionary in data.parts:
		if part.name != part_name:
			continue
		var surface := (kinds as Array).find(int(part.surface))
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, indices.size(), 3):
			if indices[t] >= int(part.first) and indices[t] < int(part.first) + int(part.count):
				out.append(vertices[indices[t]])
				out.append(vertices[indices[t + 1]])
				out.append(vertices[indices[t + 2]])
	return out


## First triangle a ray meets: {distance, facing} where facing > 0 means it was hit from behind (ray inside a solid).
func _first_hit(faces: PackedVector3Array, from: Vector3, direction: Vector3) -> Dictionary:
	var best := {}
	var best_distance := INF
	for t in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, direction, faces[t], faces[t + 1], faces[t + 2])
		if hit == null:
			continue
		var distance := from.distance_to(hit as Vector3)
		if distance < best_distance:
			best_distance = distance
			var outward := -(faces[t + 1] - faces[t]).cross(faces[t + 2] - faces[t]).normalized()
			best = {"distance": distance, "facing": outward.dot(direction)}
	return best


# -- animation -----------------------------------------------------------------------------------------

func _animation(look: String, avatar: Node3D, data: Dictionary) -> void:
	var skeleton: Skeleton3D = avatar.skeleton
	var mesh: ArrayMesh = data.mesh
	var bone_count := skeleton.get_bone_count()
	var rest_inverse: Array[Transform3D] = []
	for i in bone_count:
		rest_inverse.append(skeleton.get_bone_global_rest(i).affine_inverse())
	var surface_vertices := PackedVector3Array()
	var surface_bones := PackedInt32Array()
	var surface_weights := PackedFloat32Array()
	var edges: Array = []
	# The main and glow surfaces; the team surface follows the same rules, so one pass over all is enough.
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var base := surface_vertices.size()
		surface_vertices.append_array(arrays[Mesh.ARRAY_VERTEX])
		surface_bones.append_array(arrays[Mesh.ARRAY_BONES])
		surface_weights.append_array(arrays[Mesh.ARRAY_WEIGHTS])
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, indices.size(), 15):
			edges.append([base + indices[t], base + indices[t + 1]])
			edges.append([base + indices[t + 1], base + indices[t + 2]])
	# Forearm / hand vertices (fully on the arm bones, beyond the elbow) for the torso clearance.
	var arm_bones := {}
	for name in ["lowerarm.l", "wrist.l", "hand.l", "lowerarm.r", "wrist.r", "hand.r"]:
		arm_bones[skeleton.find_bone(name)] = true
	var forearm: PackedInt32Array = []
	for k in surface_vertices.size():
		if absf(surface_vertices[k].x) < 0.5:
			continue
		var weight_on_arm := 0.0
		for w in 4:
			if arm_bones.has(surface_bones[k * 4 + w]):
				weight_on_arm += surface_weights[k * 4 + w]
		if weight_on_arm > 0.95:
			forearm.append(k)
	var torso_tubes: Array = []
	for tube_data: Dictionary in data.body_tubes:
		if tube_data.name == "Torso" or tube_data.name == "Pelvis":
			torso_tubes.append(tube_data)
	var chest := skeleton.find_bone("chest")
	var player: AnimationPlayer = avatar.lower
	var min_ratio := 10.0
	var max_ratio := 0.0
	var worst_forearm := 10.0
	var worst_edge := ""
	var owner := PackedStringArray()
	owner.resize(surface_vertices.size())
	var base_index := 0
	for surface in mesh.get_surface_count():
		for part: Dictionary in data.parts:
			if int(part.surface) == surface:
				for k in int(part.count):
					owner[base_index + int(part.first) + k] = String(part.name)
		base_index += mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX].size()
	var finite := true
	for clip: String in CLIPS:
		avatar.play_base(clip, 1.0, true)
		for t: float in CLIPS[clip]:
			player.seek(t, true)
			await process_frame
			var matrices: Array[Transform3D] = []
			for i in bone_count:
				matrices.append(skeleton.get_bone_global_pose(i) * rest_inverse[i])
			var posed := PackedVector3Array()
			posed.resize(surface_vertices.size())
			for k in surface_vertices.size():
				var p := Vector3.ZERO
				for w in 4:
					var weight := surface_weights[k * 4 + w]
					if weight > 0.0:
						p += (matrices[surface_bones[k * 4 + w]] * surface_vertices[k]) * weight
				posed[k] = p
				if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)):
					finite = false
			for edge: Array in edges:
				var rest_length := surface_vertices[edge[0]].distance_to(surface_vertices[edge[1]])
				if rest_length < 0.01:
					continue
				var ratio := posed[edge[0]].distance_to(posed[edge[1]]) / rest_length
				if ratio < min_ratio or ratio > max_ratio:
					worst_edge = "%s %.1fs in %s" % [owner[edge[0]], t, clip]
				min_ratio = minf(min_ratio, ratio)
				max_ratio = maxf(max_ratio, ratio)
			var chest_inverse := matrices[chest].affine_inverse()
			for k in range(0, forearm.size(), 3):
				var rest_point := chest_inverse * posed[forearm[k]]
				for tube_data: Dictionary in torso_tubes:
					worst_forearm = minf(worst_forearm, KIT.tube_metric(tube_data, rest_point))
	print("%s skin: edge ratio %.2f..%.2f (last extreme: %s), forearm clearance %.2f" % [look, min_ratio, max_ratio, worst_edge, worst_forearm])
	_check(finite, "%s skinned vertices stay finite in every clip" % look)
	_check(min_ratio >= MIN_EDGE_RATIO and max_ratio <= MAX_EDGE_RATIO, "%s skin does not collapse or tear (edge ratio %.2f..%.2f, allowed %.2f..%.2f)" % [look, min_ratio, max_ratio, MIN_EDGE_RATIO, MAX_EDGE_RATIO])
	_check(worst_forearm >= MIN_FOREARM_CLEARANCE, "%s forearms and hands stay out of the torso in every clip (clearance %.2f)" % [look, worst_forearm])


# -- different bodies, not recolours ------------------------------------------------------------------------

func _distinct(profiles: Dictionary) -> void:
	var looks: Array = SOLDIER.LOOKS
	var name_sets := {}
	for look: String in looks:
		var names := {}
		for part: Dictionary in profiles[look].parts:
			names[String(part.name)] = true
		name_sets[look] = names
	for look: String in looks:
		var unique := 0
		for part_name: String in name_sets[look]:
			var shared := false
			for other: String in looks:
				if other != look and (name_sets[other] as Dictionary).has(part_name):
					shared = true
			if not shared:
				unique += 1
		_check(unique >= 6, "%s has %d parts no other look has (gear of its own)" % [look, unique])
	for i in looks.size():
		for j in range(i + 1, looks.size()):
			var first: PackedFloat32Array = profiles[looks[i]].profile
			var second: PackedFloat32Array = profiles[looks[j]].profile
			var difference := 0.0
			for k in first.size():
				difference += absf(first[k] - second[k])
			_check(difference > 0.45, "%s and %s have different silhouettes (profile difference %.2f)" % [looks[i], looks[j], difference])
			var height_difference := absf(float(profiles[looks[i]].height) - float(profiles[looks[j]].height))
			var heads := absf(float(SOLDIER.STYLES[looks[i]].head) - float(SOLDIER.STYLES[looks[j]].head))
			_check(difference > 0.45 or height_difference > 0.03 or heads > 0.02, "%s and %s differ in outline" % [looks[i], looks[j]])


# -- textures ----------------------------------------------------------------------------------------------

func _textures() -> void:
	var albedos := {}
	for look: String in SOLDIER.LOOKS:
		for kind: String in ["albedo", "normal", "rm"]:
			var path := "%s%s_%s.png" % [SOLDIER.TEXTURE_DIR, look, kind]
			_check(ResourceLoader.exists(path), "%s %s texture is imported (%s)" % [look, kind, path])
		var albedo := load("%s%s_albedo.png" % [SOLDIER.TEXTURE_DIR, look]) as Texture2D
		var normal := load("%s%s_normal.png" % [SOLDIER.TEXTURE_DIR, look]) as Texture2D
		var rm := load("%s%s_rm.png" % [SOLDIER.TEXTURE_DIR, look]) as Texture2D
		if albedo == null or normal == null or rm == null:
			continue
		_check(albedo.get_width() == TEXTURES.ALBEDO_SIZE and normal.get_width() == TEXTURES.ALBEDO_SIZE and rm.get_width() == TEXTURES.RM_SIZE, "%s textures are %d / %d px" % [look, TEXTURES.ALBEDO_SIZE, TEXTURES.RM_SIZE])
		# The imported textures are VRAM-compressed (S3TC / ETC2): decompress a copy to read pixels.
		_check(albedo.get_image().is_compressed() and normal.get_image().is_compressed() and rm.get_image().is_compressed(), "%s textures are imported VRAM-compressed" % look)
		var albedo_image := _readable(albedo)
		var normal_image := _readable(normal)
		var rm_image := _readable(rm)
		_check(albedo.get_image().has_mipmaps() and normal.get_image().has_mipmaps() and rm.get_image().has_mipmaps(), "%s textures carry mipmaps" % look)
		albedos[look] = albedo_image
		# Normal map: not flat (the weave / plates / rivets), unit-ish vectors.
		var normal_variance := 0.0
		for y in range(0, normal_image.get_height(), 4):
			for x in range(0, normal_image.get_width(), 4):
				var c := normal_image.get_pixel(x, y)
				normal_variance += absf(c.r - 0.5) + absf(c.g - 0.5)
		_check(normal_variance > 40.0, "%s normal map has surface detail (%.0f)" % [look, normal_variance])
		# Material data: the metal cell is conductive and shiny, cloth is rough and (but for a few conductive traces on the neon suit) not metal.
		var cell := TEXTURES.RM_SIZE / TEXTURES.GRID
		var metal := _cell_mean(rm_image, 6, cell)
		var cloth := _cell_mean(rm_image, 0, cell)
		var glass := _cell_mean(rm_image, 9, cell)
		_check(metal.b > 0.7 and cloth.b < 0.2, "%s metal cell is metallic (%.2f), cloth is not (%.2f)" % [look, metal.b, cloth.b])
		_check(cloth.g > 0.7 and glass.g < 0.25 and metal.g < 0.55, "%s roughness: cloth %.2f, glass %.2f, metal %.2f" % [look, cloth.g, glass.g, metal.g])
	var looks: Array = SOLDIER.LOOKS
	for i in looks.size():
		for j in range(i + 1, looks.size()):
			if not albedos.has(looks[i]) or not albedos.has(looks[j]):
				continue
			var a: Image = albedos[looks[i]]
			var b: Image = albedos[looks[j]]
			var difference := 0.0
			var samples := 0
			for y in range(0, a.get_height(), 3):
				for x in range(0, a.get_width(), 3):
					var ca := a.get_pixel(x, y)
					var cb := b.get_pixel(x, y)
					difference += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
					samples += 1
			_check(difference / float(samples) > 0.12, "%s and %s textures are different (mean difference %.2f)" % [looks[i], looks[j], difference / float(samples)])


func _readable(texture: Texture2D) -> Image:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	return image


func _cell_mean(image: Image, cell_index: int, cell: int) -> Color:
	var total := Color(0, 0, 0, 0)
	var count := 0
	var ox := (cell_index % KIT.GRID) * cell
	var oy := (cell_index / KIT.GRID) * cell
	for y in range(oy + 2, oy + cell - 2, 2):
		for x in range(ox + 2, ox + cell - 2, 2):
			total += image.get_pixel(x, y)
			count += 1
	return total / float(count)
