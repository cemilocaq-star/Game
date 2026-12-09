extends SceneTree
## The six soldier looks must not be recolours of one body: each has its own head size and body bulk, the torso is
## tapered (wider at the shoulders than at the waist), the head is large enough to read at a distance, the face
## parts still sit under the (scaled) head, and the part and material counts stay inside the budget.

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const SOLDIER := preload("res://scripts/soldier_builder.gd")

const HEAD_MIN := 1.15
const HEAD_MAX := 1.45
const MAX_PARTS := 70
const MAX_MATERIALS := 30
## Parts only this look has (scripts/soldier_builder.gd `_signature`): a look is more than a recolour.
const SIGNATURE := {
	"operator": ["Radio", "Bedroll", "ThighWrap_l"], "scout": ["ScarfRing", "ScarfTail", "SockStripe_l"],
	"neon": ["Core", "SpineLight", "ThighGlow_l"], "ghost": ["Strap", "Gaiter", "ThroatMic"],
	"vanguard": ["ChestPlate", "Pauldron_l", "ShinGuard_l"], "sentinel": ["Cape", "Sash", "WebA"],
}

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
	var signatures: Dictionary = {}
	for look in SOLDIER.LOOKS:
		var style: Dictionary = SOLDIER.STYLES[look]
		var head := float(style.head)
		var bulk := float(style.bulk)
		_check(head >= HEAD_MIN and head <= HEAD_MAX, "%s head scale %.2f is inside %.2f..%.2f" % [look, head, HEAD_MIN, HEAD_MAX])
		_check(bulk >= 0.8 and bulk <= 1.25, "%s bulk %.2f is a sane body width" % [look, bulk])
		signatures["%.2f|%.2f" % [head, bulk]] = true
	_check(signatures.size() == SOLDIER.LOOKS.size(), "every look has its own head/body proportions (%d of %d)" % [signatures.size(), SOLDIER.LOOKS.size()])

	for outfit in SOLDIER.OUTFIT_LOOKS.keys():
		var look: String = SOLDIER.OUTFIT_LOOKS[outfit]
		var avatar := AVATAR.new()
		root.add_child(avatar)
		_check(avatar.build(outfit, Color.RED), "%s builds" % outfit)
		if avatar.skeleton == null:
			avatar.queue_free()
			continue
		var skeleton: Skeleton3D = avatar.skeleton
		var head_attachment := skeleton.get_node_or_null(SOLDIER.ATTACH_PREFIX + "head") as Node3D
		_check(head_attachment != null, "%s has a head attachment" % look)
		if head_attachment != null:
			_check(is_equal_approx(head_attachment.scale.x, float(SOLDIER.STYLES[look].head)), "%s head attachment carries its scale" % look)
			_check(head_attachment.find_child("FaceEyeL", true, false) != null and head_attachment.find_child("FaceEyeR", true, false) != null, "%s eyes are children of the head" % look)
			_check(head_attachment.find_child("FaceBrowL", true, false) != null, "%s brows are children of the head" % look)
		var waist := _mesh(skeleton, "Waist")
		var chest := _mesh(skeleton, "Chest")
		_check(waist != null and chest != null, "%s has a waist and a chest" % look)
		if waist != null and chest != null:
			var waist_mesh := waist.mesh as CylinderMesh
			var chest_mesh := chest.mesh as CylinderMesh
			_check(chest_mesh != null and waist_mesh != null, "%s torso is tapered cylinders, not flat boxes" % look)
			if chest_mesh != null and waist_mesh != null:
				_check(chest_mesh.top_radius > waist_mesh.bottom_radius * 1.25, "%s shoulders are wider than the waist" % look)
				_check(chest.scale.z < 0.8, "%s chest is flatter front to back than wide" % look)
		for other in SIGNATURE.keys():
			for part in SIGNATURE[other]:
				var present := skeleton.find_child(part, true, false) != null
				_check(present == (other == look), "%s: signature part %s of %s is %s" % [look, part, other, "present" if present else "absent"])
				if present:
					var instance := skeleton.find_child(part, true, false) as GeometryInstance3D
					_check(instance != null and instance.visibility_range_end > 0.0 and instance.visibility_range_end <= SOLDIER.SIGNATURE_DRAW_DISTANCE + 0.01, "%s: %s is culled at a distance" % [look, part])
		var parts := 0
		var materials: Dictionary = {}
		for mesh_instance in _meshes(skeleton):
			parts += 1
			if mesh_instance.material_override != null:
				materials[mesh_instance.material_override] = true
		_check(parts <= MAX_PARTS, "%s uses %d parts (budget %d)" % [look, parts, MAX_PARTS])
		_check(materials.size() <= MAX_MATERIALS, "%s uses %d materials (budget %d)" % [look, materials.size(), MAX_MATERIALS])
		print("LOOK %s parts=%d materials=%d" % [look, parts, materials.size()])
		avatar.queue_free()
		await process_frame

	if failures.is_empty():
		print("PASS: %d soldier silhouette checks" % checks)
		quit(0)
	else:
		quit(1)


func _mesh(skeleton: Skeleton3D, part_name: String) -> MeshInstance3D:
	return skeleton.find_child(part_name, true, false) as MeshInstance3D


func _meshes(node: Node) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	for child in node.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null and not String(child.name).begins_with("Face"):
			found.append(child)
		found.append_array(_meshes(child))
	return found
