extends SceneTree
## Renders the real Player's first-person view in a small studio and measures the viewmodel:
##   * aspect matrix 16:9, 18:9, 20:9, 4:3 (free space and aimed),
##   * a wall 2.0 / 0.6 / 0.3 / 0.1 m in front of the eye (the weapon must stay visible, never cut),
##   * a different camera FOV (sprint-like 100 deg) to show the weapon keeps its size.
## The weapon+arms pixels are found by differencing against the same frame with the pivot hidden.
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_viewmodel.gd
## Writes PNGs and viewmodel_report.json; exits 1 when a check fails. Software GL: pictures and pixel counts, not timing.
## OXENWAR_BASELINE=1 keeps the stock materials (no viewmodel projection) so the "before" can be rendered too.

const PLAYER := preload("res://scripts/player.gd")

var out := ""
var player
var camera: Camera3D
var wall: StaticBody3D
var report := {"shots": [], "checks": []}
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	report.checks.append({"ok": ok, "what": message})
	if not ok:
		failed = true
		print("CHECK FAILED: ", message)


func _frames(count: int = 3) -> void:
	for _i in range(count):
		await process_frame
	await RenderingServer.frame_post_draw


func _image() -> Image:
	return root.get_texture().get_image()


## Pixels that differ between two images, as {count, bbox}.
func _diff(a: Image, b: Image) -> Dictionary:
	var min_p := Vector2i(1 << 20, 1 << 20)
	var max_p := Vector2i(-1, -1)
	var count := 0
	for y in range(a.get_height()):
		for x in range(a.get_width()):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				count += 1
				min_p = Vector2i(mini(min_p.x, x), mini(min_p.y, y))
				max_p = Vector2i(maxi(max_p.x, x), maxi(max_p.y, y))
	return {"count": count, "min": min_p, "max": max_p}


func _shot(name: String, size: Vector2i, wall_distance: float, aim: bool = false, fov_override: float = 0.0) -> Dictionary:
	root.size = size
	player.set("_aim_held", aim)
	player.set("ui_blocked", not aim) # aiming is ignored while the UI is blocked
	wall.visible = wall_distance > 0.0
	wall.position = Vector3(0.0, 1.5, -0.34 - maxf(wall_distance, 0.1))
	(wall.get_node("Shape") as CollisionShape3D).disabled = wall_distance <= 0.0
	# let the ADS blend and the wall pull-back settle, then (for an FOV test) freeze the player so its own
	# camera-feel code cannot overwrite the FOV we force
	var pivot: Node3D = player.get("_weapon_pivot")
	player.set_process(true)
	for _i in range(40):
		await process_frame
	if fov_override > 0.0:
		player.set_process(false)
		camera.fov = fov_override
		await process_frame
	await RenderingServer.frame_post_draw
	var with_weapon := _image()
	with_weapon.save_png(out.path_join(name + ".png"))
	var layer_before := camera.cull_mask
	pivot.visible = false
	await process_frame
	await RenderingServer.frame_post_draw
	var without := _image()
	pivot.visible = true
	player.set_process(true)
	var d := _diff(with_weapon, without)
	var entry := {"name": name, "size": [size.x, size.y], "wall": wall_distance, "aim": aim, "fov": camera.fov,
		"pixels": d.count, "share": float(d.count) / float(size.x * size.y), "bbox": [d.min.x, d.min.y, d.max.x, d.max.y]}
	report.shots.append(entry)
	print("VIEWMODEL ", JSON.stringify(entry))
	return entry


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
	var arms := (player.get("_blaster_model") as Node3D).get_node_or_null("ViewArms")
	_check(arms != null, "the first-person arms exist on the weapon model")
	_check(not player.get("third_person"), "first-person view is active")

	var aspects := {"16x9": Vector2i(960, 540), "18x9": Vector2i(1080, 540), "20x9": Vector2i(1200, 540), "4x3": Vector2i(800, 600)}
	var free_share := {}
	var free_aim := {}
	for key in aspects:
		var size: Vector2i = aspects[key]
		var rest := await _shot("aspect_%s_rest" % key, size, 0.0)
		free_aim[key] = await _shot("aspect_%s_aim" % key, size, 0.0, true)
		free_share[key] = rest.share
		var b: Array = rest.bbox
		_check(rest.pixels > 800, "%s: the weapon and arms are drawn" % key)
		var aimed: Dictionary = free_aim[key]
		_check(float(aimed.bbox[0] + aimed.bbox[2]) * 0.5 < float(b[0] + b[2]) * 0.5 - 5.0, "%s: aiming moves the weapon toward the screen centre" % key)
		_check(b[2] < size.x and b[3] <= size.y - 1 and b[0] >= 0 and b[1] >= 0, "%s: viewmodel bbox stays inside the frame" % key)
		_check(b[0] > size.x * 0.12, "%s: viewmodel does not cross to the far left" % key)
		_check(b[1] > size.y * 0.20, "%s: viewmodel leaves the upper fifth of the screen free" % key)
	# Walls: the weapon must stay drawn (not cut away) however close the wall is.
	var reference := await _shot("wall_free", Vector2i(960, 540), 0.0)
	for d in [2.0, 0.6, 0.3, 0.1]:
		var shot := await _shot("wall_%03dcm" % int(round(d * 100.0)), Vector2i(960, 540), d)
		_check(shot.pixels > 0.55 * reference.pixels, "wall at %.1f m: weapon+arms keep >=55%% of their free-space pixels (%d vs %d)" % [d, shot.pixels, reference.pixels])
	# FOV independence: a sprint-like FOV must not change the viewmodel's pixels.
	var wide := await _shot("fov_100", Vector2i(960, 540), 0.0, false, 100.0)
	var narrow := await _shot("fov_60", Vector2i(960, 540), 0.0, false, 60.0)
	var bounds := OS.get_environment("OXENWAR_BASELINE") == "1"
	# both shots are frozen (no sway), so they are directly comparable
	_check(absf(float(wide.pixels) - float(narrow.pixels)) / float(narrow.pixels) < 0.04, "FOV 100 vs 60: weapon size unchanged (%d vs %d px)" % [wide.pixels, narrow.pixels])
	_check(absi((wide.bbox[2] - wide.bbox[0]) - (narrow.bbox[2] - narrow.bbox[0])) <= 8, "FOV 100 vs 60: bbox width unchanged")
	# Every weapon, resting pose, free space: drawn, on screen, and (with a close wall) still drawn.
	var catalog := load("res://scripts/weapon_catalog.gd")
	var reference_by_weapon := {}
	for id in catalog.ORDER:
		player.call("set_selected_weapon", id)
		for _i in range(70): # equip animation
			await process_frame
		var free_shot := await _shot("weapon_%s" % id, Vector2i(960, 540), 0.0)
		var near_shot := await _shot("weapon_%s_wall" % id, Vector2i(960, 540), 0.15)
		_check(free_shot.pixels > 800 and free_shot.bbox[2] < 960 and free_shot.bbox[0] > 120, "%s: drawn and on screen" % id)
		_check(near_shot.pixels > 0.55 * free_shot.pixels, "%s: not cut by a wall at 0.15 m (%d vs %d)" % [id, near_shot.pixels, free_shot.pixels])
	var file := FileAccess.open(out.path_join("viewmodel_report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print("VIEWMODEL checks: ", report.checks.size(), " failed: ", failed)
	quit(1 if failed and not bounds else 0)
