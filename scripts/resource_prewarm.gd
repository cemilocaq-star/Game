extends RefCounted
## Builds, once and behind the loading screen, what would otherwise be built the first time it appears in
## a fight: the soldier bodies of every look (mesh building costs tens of milliseconds each), the weapon
## models and the ox. Everything is drawn for a few frames in front of the camera, so the textures are
## uploaded and the shaders compiled before anybody is standing there. The meshes stay in the builders'
## own caches; the copies made here are freed again.

const SKELETAL_AVATAR := preload("res://scripts/skeletal_avatar.gd")
const WEAPON_MODEL := preload("res://scripts/weapon_model.gd")
const WEAPON_CATALOG := preload("res://scripts/weapon_catalog.gd")
const OX_MODEL := preload("res://scripts/ox/ox_model.gd")
const FILES := ["res://assets/characters/kaykit/Rogue.glb"]

## One soldier per look; the outfit ids are the ones the server can send.
const OUTFITS := ["outfit_default", "outfit_runner", "outfit_neon", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel"]
const DRAW_FRAMES := 3


## Awaits a few frames. `report` (optional) gets (fraction 0..1). Returns the loaded files, which the
## caller keeps so they are not read from disk again.
static func run(parent: Node, camera: Camera3D, report: Callable = Callable()) -> Array[Resource]:
	var keep: Array[Resource] = []
	if parent == null or not parent.is_inside_tree() or camera == null:
		return keep
	var tree := parent.get_tree()
	for path in FILES:
		if ResourceLoader.exists(path):
			keep.append(load(path))
	var stage := Node3D.new()
	stage.name = "PrewarmStage"
	parent.add_child(stage)
	# Six metres ahead of the camera and inside its view; the loading screen covers it.
	stage.global_transform = camera.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, -1.0, -6.0))
	var total := OUTFITS.size() + 1
	for index in range(OUTFITS.size()):
		var avatar := SKELETAL_AVATAR.new()
		stage.add_child(avatar)
		if avatar.build(OUTFITS[index], Color("#4C91FF")):
			avatar.position = Vector3(-2.0 + float(index) * 0.8, 0.0, 0.0)
		if report.is_valid():
			report.call(float(index + 1) / float(total))
		await tree.process_frame
		if not is_instance_valid(stage):
			return keep
	var column := 0
	for weapon_id in WEAPON_CATALOG.ORDER:
		var data: Dictionary = WEAPON_CATALOG.WEAPONS[weapon_id]
		var model: Node3D = WEAPON_MODEL.build(weapon_id, data.get("color", Color.WHITE), "")
		stage.add_child(model)
		model.position = Vector3(-2.0 + float(column) * 0.45, 2.1, 0.0)
		column += 1
	# The stampede's animal and its material.
	var ox: Node3D = OX_MODEL.build()
	stage.add_child(ox)
	ox.position = Vector3(0.0, -0.5, -2.0)
	for frame in range(DRAW_FRAMES):
		await tree.process_frame
	if is_instance_valid(stage):
		stage.queue_free()
	if report.is_valid():
		report.call(1.0)
	return keep
