extends SceneTree
## Per-state viewmodel pictures (hip, ADS, reload 25/50/75 %, recoil, weapon switch, wall) for every weapon,
## at a desktop (16:9) and a wide phone (20:9) viewport, 
##   OXENWAR_CAPTURE_DIR=<dir> [OXENWAR_WEAPONS=pistol,rifle] xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_viewmodel_states.gd
## Older, general capture (kept for the aspect/wall/FOV numbers):
##   * aspect matrix 16:9, 18:9, 20:9, 4:3 (free space and aimed),
##   * a wall 2.0 / 0.6 / 0.3 / 0.1 m in front of the eye (the weapon must stay visible, never cut),
##   * a different camera FOV (sprint-like 100 deg) to show the weapon keeps its size.
## The weapon+arms pixels are found by differencing against the same frame with the pivot hidden.
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_viewmodel.gd

const PLAYER := preload("res://scripts/player.gd")
const SIZES := {"desk": Vector2i(960, 540), "phone": Vector2i(1200, 540)}


var out := ""
var player
var camera: Camera3D
var wall: StaticBody3D


func _initialize() -> void:
	call_deferred("_run")


func _frames(count: int = 3) -> void:
	for _i in range(count):
		await process_frame
	await RenderingServer.frame_post_draw


func _image() -> Image:
	return root.get_texture().get_image()


var metrics: Array = []


static func _differs(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06


func _frame_state(name: String, size: Vector2i, aim: bool, reload_t: float, switch_t: float, fire: bool, wall_d: float) -> void:
	root.size = size
	player.set("_aim_held", aim)
	player.set("ui_blocked", not aim)
	wall.visible = wall_d > 0.0
	wall.position = Vector3(0.0, 1.5, -0.34 - maxf(wall_d, 0.1))
	(wall.get_node("Shape") as CollisionShape3D).disabled = wall_d <= 0.0
	var anim = player.get("_view_anim")
	player.set_process(true)
	anim.reload_t = -1.0
	anim.switch_t = -1.0
	for _i in range(40):
		await process_frame
	if fire:
		anim.fire(1.0, 1.0)
		for _i in range(3):
			await process_frame
	player.set_process(false)
	if reload_t >= 0.0:
		anim.reload_t = reload_t
	if switch_t >= 0.0:
		anim.switch_t = switch_t
	player.call("_process", 0.001)
	var arms: Node3D = (player.get("_blaster_model") as Node3D).get_node("ViewArms")
	if arms.has_method("drive"): # absent in the pre-rig baseline
		arms.call("drive", anim.reload_t, (anim.switch_t / maxf(anim.switch_time, 0.01)) if anim.switch_t >= 0.0 else -1.0)
	for _i in range(40): # the rig smooths toward its target
		await process_frame
	await RenderingServer.frame_post_draw
	var shown := _image()
	shown.save_png(out.path_join(name + ".png"))
	# Crosshair check: which viewmodel pixels fall inside a disc around the screen centre (where the crosshair is drawn).
	var pivot: Node3D = player.get("_weapon_pivot")
	arms.visible = false
	await process_frame
	await RenderingServer.frame_post_draw
	var no_arms := _image()
	arms.visible = true
	pivot.visible = false
	await process_frame
	await RenderingServer.frame_post_draw
	var no_weapon := _image()
	pivot.visible = true
	var centre := Vector2(size.x * 0.5, size.y * 0.5)
	var arm_px := 0
	var all_px := 0
	var radius := 26.0 # the crosshair is ~14 px tall plus the hit marker; 26 px leaves a margin
	for y in range(int(centre.y - radius), int(centre.y + radius) + 1):
		for x in range(int(centre.x - radius), int(centre.x + radius) + 1):
			if Vector2(x, y).distance_to(centre) > radius:
				continue
			if _differs(shown.get_pixel(x, y), no_arms.get_pixel(x, y)):
				arm_px += 1
			if _differs(shown.get_pixel(x, y), no_weapon.get_pixel(x, y)):
				all_px += 1
	metrics.append({"name": name, "arm_pixels_at_crosshair": arm_px, "viewmodel_pixels_at_crosshair": all_px})
	player.set_process(true)


func _run() -> void:
	out = OS.get_environment("OXENWAR_CAPTURE_DIR")
	if out.is_empty():
		push_error("set OXENWAR_CAPTURE_DIR")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(960, 540)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#9DB0C2")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#C8D2E0")
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	root.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.light_energy = 1.0
	root.add_child(sun)
	var floor_body := StaticBody3D.new()
	var floor_mesh := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(40.0, 0.2, 40.0)
	floor_mesh.mesh = plane
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#7C8A63")
	floor_mesh.material_override = floor_material
	floor_body.add_child(floor_mesh)
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	(floor_shape.shape as BoxShape3D).size = plane.size
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.1, 0.0)
	root.add_child(floor_body)
	# A brick-ish wall with a stripe so a cut or a missing weapon is obvious.
	wall = StaticBody3D.new()
	var wall_mesh := MeshInstance3D.new()
	wall_mesh.name = "Mesh"
	var slab := BoxMesh.new()
	slab.size = Vector3(12.0, 6.0, 0.3)
	wall_mesh.mesh = slab
	var wall_material := StandardMaterial3D.new()
	wall_material.albedo_color = Color("#C9743F")
	wall_mesh.material_override = wall_material
	wall.add_child(wall_mesh)
	var wall_shape := CollisionShape3D.new()
	wall_shape.name = "Shape"
	wall_shape.shape = BoxShape3D.new()
	(wall_shape.shape as BoxShape3D).size = slab.size
	wall.add_child(wall_shape)
	root.add_child(wall)
	player = PLAYER.new()
	player.position = Vector3(0.0, 0.05, 0.0)
	root.add_child(player)
	await _frames(3)
	player.set("_intro_left", 0.0)
	player.set("ui_blocked", true) # no input, no mouse capture side effects
	camera = player.get("_camera")
	await _frames(3)

	var catalog := load("res://scripts/weapon_catalog.gd")
	var wanted := OS.get_environment("OXENWAR_WEAPONS")
	var ids: Array = catalog.ORDER if wanted.is_empty() else Array(wanted.split(","))
	var states := {
		"hip": [false, -1.0, -1.0, false, 0.0], "ads": [true, -1.0, -1.0, false, 0.0],
		"rel25": [false, 0.25, -1.0, false, 0.0], "rel50": [false, 0.5, -1.0, false, 0.0], "rel75": [false, 0.75, -1.0, false, 0.0],
		"fire": [false, -1.0, -1.0, true, 0.0], "switch": [false, -1.0, 0.5, false, 0.0], "wall": [false, -1.0, -1.0, false, 0.12],
	}
	for id in ids:
		player.call("set_selected_weapon", id)
		for _i in range(70):
			await process_frame
		for size_key in SIZES:
			for state in states:
				var s: Array = states[state]
				await _frame_state("%s_%s_%s" % [id, state, size_key], SIZES[size_key], s[0], s[1], s[2], s[3], s[4])
		print("STATES done ", id)
	var f := FileAccess.open(out.path_join("crosshair_metrics.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(metrics, "  "))
	f.close()
	quit(0)
