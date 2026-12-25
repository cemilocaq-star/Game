extends SceneTree
## Engine-side probe for tools/verify_invariants/verify_invariants.py (the engine is needed for the skinned meshes,
## the AnimationPlayer clips and the map builder). Prints one line, `INVARIANT_JSON:{...}`, and quits.
##   godot --headless --path . --script tools/verify_invariants/probe.gd
##
## Read-only: it builds avatars and the map in memory and changes nothing on disk.

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const SOLDIER := preload("res://scripts/soldier_builder.gd")
const FACE := preload("res://scripts/face_expression.gd")
const EMOTES := preload("res://scripts/emote_catalog.gd")
const CITADEL := preload("res://scripts/maps/map_citadel.gd")

const STEP := Vector3.ONE * 0.0001


func _initialize() -> void:
	call_deferred("_run")


func _r3(value: float) -> float:
	return snappedf(value, 0.001)


func _skeleton_info(skeleton: Skeleton3D) -> Dictionary:
	var bones: Array = []
	var rest: Array = []
	for index in skeleton.get_bone_count():
		var parent := skeleton.get_bone_parent(index)
		var parent_name := skeleton.get_bone_name(parent) if parent >= 0 else ""
		bones.append("%s<%s" % [skeleton.get_bone_name(index), parent_name])
		var origin := skeleton.get_bone_rest(index).origin
		rest.append("%s|%s,%s,%s" % [skeleton.get_bone_name(index), _r3(origin.x), _r3(origin.y), _r3(origin.z)])
	return {"bones": bones, "rest": rest}


func _animation_info(player: AnimationPlayer) -> Array:
	var clips: Array = []
	for clip_name in player.get_animation_list():
		var animation := player.get_animation(clip_name)
		clips.append("%s|%s|%d" % [clip_name, _r3(animation.length), animation.get_track_count()])
	clips.sort()
	return clips


## Skin-weight rules that must hold for any geometry: at most four influences, weights add up to one, nobody unweighted.
func _weight_stats(mesh: ArrayMesh) -> Dictionary:
	var vertices := 0
	var max_influences := 0
	var unweighted := 0
	var min_sum := 99.0
	var max_sum := 0.0
	var triangles := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices = arrays[Mesh.ARRAY_INDEX]
		triangles += (indices.size() if indices != null and not indices.is_empty() else positions.size()) / 3
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		vertices += positions.size()
		if bones == null or weights == null or positions.is_empty():
			unweighted += positions.size()
			continue
		var stride: int = weights.size() / positions.size()
		for vertex in positions.size():
			var influences := 0
			var total := 0.0
			for k in stride:
				var weight: float = weights[vertex * stride + k]
				if weight > 0.0001:
					influences += 1
					total += weight
			max_influences = maxi(max_influences, influences)
			if total <= 0.0001:
				unweighted += 1
			min_sum = minf(min_sum, total)
			max_sum = maxf(max_sum, total)
	return {"vertices": vertices, "triangles": triangles, "max_influences": max_influences, "unweighted": unweighted,
		"min_weight_sum": snappedf(min_sum, 0.0001), "max_weight_sum": snappedf(max_sum, 0.0001), "surfaces": mesh.get_surface_count()}


func _collision_lines(holder: Node) -> PackedStringArray:
	var lines := PackedStringArray()
	var stack: Array = [holder]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if not node is CollisionShape3D:
			continue
		var shape_node := node as CollisionShape3D
		var line := "%s|%s|%s|%s" % [holder.get_path_to(node), str(shape_node.global_transform.origin.snapped(STEP)),
			str(shape_node.global_transform.basis.get_euler().snapped(STEP)), shape_node.disabled]
		var body := node.get_parent()
		if body is CollisionObject3D:
			line += "|L%d/M%d" % [body.collision_layer, body.collision_mask]
		var shape := shape_node.shape
		if shape is BoxShape3D:
			line += "|box%s" % str(shape.size.snapped(STEP))
		elif shape is CylinderShape3D:
			line += "|cyl%s/%s" % [shape.radius, shape.height]
		elif shape is CapsuleShape3D:
			line += "|cap%s/%s" % [shape.radius, shape.height]
		elif shape is SphereShape3D:
			line += "|sph%s" % shape.radius
		elif shape is ConvexPolygonShape3D:
			line += "|convex%s" % str(var_to_str(shape.points).sha256_text())
		elif shape is ConcavePolygonShape3D:
			line += "|concave%s" % str(var_to_str(shape.get_faces()).sha256_text())
		elif shape != null:
			line += "|" + shape.get_class()
		lines.append(line)
	lines.sort()
	return lines


## The same lines without the node path. Auto-named siblings (`@StaticBody3D@123`) renumber when a decoration node is
## added, which changes the path hash although no shape moved; this hash only changes when a shape does.
func _geometry_lines(holder: Node) -> PackedStringArray:
	var lines := PackedStringArray()
	for line in _collision_lines(holder):
		lines.append(line.split("|", false, 1)[1])
	lines.sort()
	return lines


func _run() -> void:
	var out := {"characters": {}, "face": {}, "collision": {}, "gameplay_points": {}}
	for outfit: String in SOLDIER.OUTFIT_LOOKS:
		var look: String = SOLDIER.OUTFIT_LOOKS[outfit]
		var avatar := AVATAR.new()
		root.add_child(avatar)
		if not avatar.build(outfit, Color.RED):
			out.characters[look] = {"error": "build failed"}
			continue
		var skeleton: Skeleton3D = avatar.skeleton
		var info := _skeleton_info(skeleton)
		var data := SOLDIER.mesh_data(skeleton, look)
		var parts: Array = []
		for child in skeleton.get_children():
			if child is MeshInstance3D:
				parts.append(String(child.name))
		parts.sort()
		out.characters[look] = {"bones": info.bones, "rest": info.rest, "animations": _animation_info(avatar.lower),
			"mesh_nodes": parts, "mesh": _weight_stats(data.mesh)}
		avatar.queue_free()
	out.face = {"expressions": FACE.ALL, "channels": FACE.CHANNELS, "expression_table": FACE.EXPRESSIONS.keys(),
		"personality_looks": FACE.PERSONALITIES.keys(), "emotes": EMOTES.IDS}
	for full in [true, false]:
		var holder := Node3D.new()
		root.add_child(holder)
		CITADEL.build(holder, full)
		var lines := _collision_lines(holder)
		out.collision["full" if full else "base"] = {"shapes": lines.size(), "sha256": "\n".join(lines).sha256_text(), "geometry_sha256": "\n".join(_geometry_lines(holder)).sha256_text()}
		holder.queue_free()
		await process_frame
	var points: Array = []
	for team in ["blue", "red"]:
		for slot in 8:
			points.append("spawn|%s|%d|%s" % [team, slot, str(CITADEL.spawn_position(team, slot).snapped(STEP))])
	for site in ["A", "B"]:
		points.append("site|%s|%s" % [site, str(CITADEL.objective_site(site).snapped(STEP))])
	points.append("size|%s" % str(CITADEL.SIZE))
	out.gameplay_points = {"lines": points, "sha256": "\n".join(points).sha256_text()}
	print("INVARIANT_JSON:" + JSON.stringify(out, "", true))
	quit(0)
