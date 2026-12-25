extends SceneTree
## Art direction (docs/overhaul/ART_DIRECTION.md) as numbers, checked on the real avatars without a display:
##  * the figure fits the hitbox (player capsule 0.38 m x 1.8 m): height, torso width, head under the capsule top,
##  * polygon budget per look: soldier body, team ring, whole visible figure,
##  * team colour: every look carries a team surface with shoulder bands, hip panels and a back panel, and the team
##    surface covers a minimum share of the body area,
##  * the six silhouettes differ (torso width, arm and leg thickness, head size ranking has at least 4 distinct profiles),
##  * animation: idle, walk, run and death are different poses (stride, head height) and death ends low.
## The pictures and the hue-classifier at distance come from tools/qa/measure_characters.gd (needs a display).

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const SOLDIER := preload("res://scripts/soldier_builder.gd")
const LOOKS_SPEC := preload("res://scripts/soldier_looks.gd")

const CAPSULE_RADIUS := 0.38
const CAPSULE_HEIGHT := 1.8
const MAX_BODY_TRIANGLES := 6500
const MAX_RING_TRIANGLES := 400
const MAX_FIGURE_TRIANGLES := 9500 ## near: body + team ring + the face parts (eyes, rims, pupils, brows)
const MAX_FAR_FIGURE_TRIANGLES := 3000 ## beyond the second LOD range: silhouette body, face parts off, team ring
const MAX_MID_FIGURE_TRIANGLES := 6600 ## between the LOD ranges: simplified body + ring + the face parts (they stay to 70 m)
const MIN_TEAM_AREA_SHARE := 0.02

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


static func _surface_area(mesh: ArrayMesh, surface: int) -> float:
	var arrays := mesh.surface_get_arrays(surface)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var area := 0.0
	for i in range(0, idx.size(), 3):
		area += 0.5 * (v[idx[i + 1]] - v[idx[i]]).cross(v[idx[i + 2]] - v[idx[i]]).length()
	return area


## Triangles drawn for a viewer `distance` metres away: visibility ranges (the body's LOD chain) are honoured.
func _triangles(node: Node, distance: float = 0.0) -> int:
	var total := 0
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var instance := n as MeshInstance3D
		var mesh := instance.mesh
		if mesh == null or not instance.is_visible_in_tree() or n.is_queued_for_deletion():
			continue
		if distance < instance.visibility_range_begin or (instance.visibility_range_end > 0.0 and distance >= instance.visibility_range_end):
			continue
		for s in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(s)
			var idx = arrays[Mesh.ARRAY_INDEX]
			total += (idx.size() if idx != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return total


## The body's LOD chain: ranges tile the distance axis without gaps or overlaps (exactly one body mesh is drawn at any distance),
## every level keeps the team surface, the skin and the overall size, and the shared look materials.
func _lod_checks(avatar: Node3D, look: String, data: Dictionary) -> void:
	var bodies: Array[MeshInstance3D] = []
	for child in avatar.skeleton.get_children():
		if child is MeshInstance3D and String(child.name).begins_with(SOLDIER.BODY_NAME):
			bodies.append(child)
	_check(bodies.size() == SOLDIER.LOD_LEVELS, "%s: %d body LOD meshes (got %d)" % [look, SOLDIER.LOD_LEVELS, bodies.size()])
	for distance in [0.0, 1.0, 10.0, 21.9, 22.0, 30.0, 54.9, 55.0, 90.0, 400.0]:
		var drawn := 0
		for body in bodies:
			if distance >= body.visibility_range_begin and (body.visibility_range_end <= 0.0 or distance < body.visibility_range_end):
				drawn += 1
		_check(drawn == 1, "%s: exactly one body mesh at %.1f m (got %d)" % [look, distance, drawn])
	avatar.set_face_distance(10.0, true)
	_check(is_equal_approx(bodies[1].visibility_range_begin, float(SOLDIER.LOD_RANGES[0]) * 0.6) and is_equal_approx(bodies[2].visibility_range_begin, float(SOLDIER.LOD_RANGES[1]) * 0.6), "%s: low quality moves the LOD ranges closer" % look)
	avatar.set_face_distance(10.0, false)
	_check(is_equal_approx(bodies[1].visibility_range_begin, float(SOLDIER.LOD_RANGES[0])), "%s: normal quality restores the ranges" % look)
	var reference := (bodies[0].mesh as ArrayMesh).get_aabb()
	var previous_triangles := 1 << 30
	for body in bodies:
		var mesh := body.mesh as ArrayMesh
		var has_team := false
		var tris := 0
		for surface in range(mesh.get_surface_count()):
			var material := body.get_surface_override_material(surface) as StandardMaterial3D
			_check(material != null, "%s %s: surface %d has its material" % [look, body.name, surface])
			if material != null and (avatar.skeleton.get_meta("team_materials") as Array).has(material):
				has_team = true
			tris += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_check(has_team, "%s %s keeps the team-colour surface" % [look, body.name])
		_check(body.skin != null and body.skeleton == NodePath(".."), "%s %s is skinned to the same skeleton" % [look, body.name])
		_check(tris < previous_triangles, "%s %s: %d triangles, fewer than the level before (%d)" % [look, body.name, tris, previous_triangles])
		previous_triangles = tris
		var aabb := mesh.get_aabb()
		_check(aabb.size.distance_to(reference.size) < reference.size.length() * 0.06, "%s %s: size stays within 6%% of the full body (%s vs %s)" % [look, body.name, str(aabb.size), str(reference.size)])


## Model-space positions of the bones that describe a pose.
func _pose(avatar: Node3D, clip: String, at: float) -> Dictionary:
	avatar.lower.play(clip, 0.0)
	avatar.lower.seek(at, true)
	avatar.lower.pause()
	avatar.lower.advance(0.0)
	var sk: Skeleton3D = avatar.skeleton
	var out := {}
	for name in ["head", "foot.l", "foot.r", "hand.l", "hand.r", "hips"]:
		var b := sk.find_bone(name)
		out[name] = sk.get_bone_global_pose(b).origin if b >= 0 else Vector3.ZERO
	return out


func _run() -> void:
	# The capsule the player uses (read from the source so this follows any future change).
	var player_text := FileAccess.get_file_as_string("res://scripts/player.gd")
	_check(player_text.contains("_capsule.radius = %.2f" % CAPSULE_RADIUS) and player_text.contains("_capsule.height = %.1f" % CAPSULE_HEIGHT),
		"the player capsule is still 0.38 x 1.8 (the numbers in the art direction)")
	_check(AVATAR.HEIGHT <= CAPSULE_HEIGHT and AVATAR.HEIGHT >= CAPSULE_HEIGHT - 0.1, "the figure is %.2f m: inside the capsule and within 10 cm of its top" % AVATAR.HEIGHT)

	var profiles := {}
	var poses := {}
	for look in AVATAR.MODELS:
		var outfit := "outfit_default"
		for key in SOLDIER.OUTFIT_LOOKS:
			if SOLDIER.OUTFIT_LOOKS[key] == look:
				outfit = key
		var avatar := AVATAR.new()
		root.add_child(avatar)
		_check(avatar.build(outfit, Color("#F05A66")), "%s builds" % look)
		await process_frame
		await process_frame # queue_free of the replaced rig meshes
		var sk: Skeleton3D = avatar.skeleton
		var data := SOLDIER.mesh_data(sk, look)
		var mesh: ArrayMesh = data.mesh
		var kinds: Array = data.kinds

		# Hitbox: torso half width (model units are metres before the avatar scales the figure to HEIGHT).
		var spec: Dictionary = LOOKS_SPEC.SPEC[look]
		var widest := 0.0
		for row in spec.torso:
			widest = maxf(widest, float(row[1]))
		var scale_factor: float = avatar._animation_scale
		_check(widest * scale_factor <= CAPSULE_RADIUS, "%s: torso half width %.2f m is inside the capsule radius %.2f" % [look, widest * scale_factor, CAPSULE_RADIUS])
		profiles[look] = "%.3f/%.2f/%.2f/%.2f" % [widest, float(spec.arm), float(spec.leg), float(spec.head_w)]

		# Budget.
		var body_tris := int(data.triangles)
		var ring := avatar.get_node("TeamRing") as MeshInstance3D
		var ring_tris := (ring.mesh as TorusMesh).rings * (ring.mesh as TorusMesh).ring_segments * 2
		var figure := _triangles(avatar, 5.0)
		_check(body_tris <= MAX_BODY_TRIANGLES, "%s: body %d <= %d triangles" % [look, body_tris, MAX_BODY_TRIANGLES])
		_check(ring_tris <= MAX_RING_TRIANGLES, "%s: team ring %d <= %d triangles (it was 4096 with the default torus)" % [look, ring_tris, MAX_RING_TRIANGLES])
		avatar.set_face_distance(120.0)
		var far_figure := _triangles(avatar, 120.0)
		avatar.set_face_distance(35.0)
		var mid_figure := _triangles(avatar, 35.0)
		avatar.set_face_distance(2.0)
		_check(mid_figure <= MAX_MID_FIGURE_TRIANGLES, "%s: mid-distance figure (LOD 1) %d <= %d triangles" % [look, mid_figure, MAX_MID_FIGURE_TRIANGLES])
		_check(mid_figure < figure * 0.75 and far_figure < mid_figure * 0.75, "%s: each LOD step is at least 25%% cheaper (%d -> %d -> %d)" % [look, figure, mid_figure, far_figure])
		_lod_checks(avatar, look, data)
		_check(far_figure <= MAX_FAR_FIGURE_TRIANGLES, "%s: far figure (face LOD off) %d <= %d triangles" % [look, far_figure, MAX_FAR_FIGURE_TRIANGLES])
		_check(figure <= MAX_FIGURE_TRIANGLES, "%s: whole visible figure %d <= %d triangles" % [look, figure, MAX_FIGURE_TRIANGLES])

		# Team colour: parts and area.
		var names := {}
		for part: Dictionary in data.parts:
			if int(part.mat) == SOLDIER.KIT.TEAM:
				names[part.name] = int(names.get(part.name, 0)) + 1
		_check(int(names.get("ShoulderBand", 0)) == 2, "%s: a shoulder band on each arm" % look)
		_check(int(names.get("HipPanel", 0)) == 2, "%s: a hip panel on each side" % look)
		_check(int(names.get("BackPanel", 0)) == 1, "%s: one back panel" % look)
		var team_area := 0.0
		var total_area := 0.0
		for s in range(mesh.get_surface_count()):
			var a := _surface_area(mesh, s)
			total_area += a
			if int(kinds[s]) == 2:
				team_area += a
		var share := team_area / maxf(total_area, 0.0001)
		_check(share >= MIN_TEAM_AREA_SHARE, "%s: team colour covers %.1f%% of the body area (>= %.0f%%)" % [look, share * 100.0, MIN_TEAM_AREA_SHARE * 100.0])
		print("%s: body %d tris, ring %d, figure %d (far %d), team area %.1f%%, torso half width %.3f m" % [look, body_tris, ring_tris, figure, far_figure, share * 100.0, widest * scale_factor])

		# Animation: idle / walk / run / death are different poses.
		if look == "operator":
			var idle := _pose(avatar, "Idle", 0.5)
			var walk := _pose(avatar, "Walking_A", 0.4)
			var run := _pose(avatar, "Running_A", 0.3)
			var death := _pose(avatar, "Death_A", 1.8)
			for key in ["idle", "walk", "run", "death"]:
				poses[key] = {"idle": idle, "walk": walk, "run": run, "death": death}[key]
			var stride_idle := absf((idle["foot.l"] - idle["foot.r"]).z)
			var stride_walk := 0.0
			var stride_run := 0.0
			for t in [0.0, 0.2, 0.4, 0.6, 0.8]:
				stride_walk = maxf(stride_walk, absf(((_pose(avatar, "Walking_A", t))["foot.l"] - (_pose(avatar, "Walking_A", t))["foot.r"]).z))
				stride_run = maxf(stride_run, absf(((_pose(avatar, "Running_A", t))["foot.l"] - (_pose(avatar, "Running_A", t))["foot.r"]).z))
			_check(stride_walk > stride_idle + 0.05, "walk strides wider than idle (%.2f vs %.2f)" % [stride_walk, stride_idle])
			_check(stride_run > stride_walk, "run strides wider than walk (%.2f vs %.2f)" % [stride_run, stride_walk])
			_check(death["head"].y < idle["head"].y * 0.6, "death ends low (head %.2f vs %.2f standing)" % [death["head"].y, idle["head"].y])
			_check(avatar.lower.has_animation("Death_A") and avatar.lower.has_animation("Death_B"), "both death clips exist")
			poses["aim"] = _pose(avatar, "2H_Ranged_Aiming", 0.4)
			var reach := {}
			for key in ["idle", "walk", "run", "aim"]:
				var pose: Dictionary = poses[key]
				reach[key] = snappedf(maxf(absf(pose["hand.l"].x), absf(pose["hand.r"].x)) * scale_factor, 0.01)
			print("hand reach from the body axis (m): ", reach, " capsule radius ", CAPSULE_RADIUS)
			print("pose: stride idle %.2f walk %.2f run %.2f, head idle %.2f death %.2f" % [stride_idle, stride_walk, stride_run, idle["head"].y, death["head"].y])
		avatar.queue_free()
		await process_frame

	var distinct := {}
	for look in profiles:
		distinct[profiles[look]] = true
	_check(distinct.size() == AVATAR.MODELS.size(), "every look has its own proportion profile (%d of %d)" % [distinct.size(), AVATAR.MODELS.size()])

	if failures.is_empty():
		print("test_art_direction: ok")
		quit(0)
	else:
		for message in failures:
			push_error(message)
		print("test_art_direction: ", failures.size(), " failure(s)")
		quit(1)
