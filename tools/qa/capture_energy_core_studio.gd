extends SceneTree
## Studio renders of the Energy Core: six fixed views, a screen close-up and a numbered frame sequence of the whole life
## cycle (plant 0..3 s, settle, fuse 35..0, defuse 0..3 s, defused) for a GIF. Simulated time, so every run is identical.
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_energy_core_studio.gd
##   OXENWAR_FORCE_TOUCH=1 draws the phone version (no OmniLight3D).
## Software GL: the pictures are for looking, not for timing.

const VISUAL := preload("res://scripts/objective/energy_core_visual.gd")
const FPS := 12.0

var core: Node3D
var camera: Camera3D
var out := ""
var frame_index := 0


func _initialize() -> void:
	call_deferred("_run")


func _snap(planted: bool, action: String, progress: float, fuse: float, result: String) -> Dictionary:
	return {"mode": "competitive", "bomb_planted": planted, "bomb_site": "A", "bomb_fuse": fuse, "objective_action": action,
		"objective_progress": progress, "objective_result": result}


func _shot(name: String, from: Vector3, target: Vector3, fov: float = 38.0) -> void:
	camera.position = from
	camera.look_at(target)
	camera.fov = fov
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func _sequence_frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out.path_join("sequence").path_join("f%03d.png" % frame_index))
	frame_index += 1


func _step(seconds: float) -> void:
	var steps := int(round(seconds * 60.0))
	for _i in range(steps):
		core.advance(1.0 / 60.0)
	core.apply_pose(VISUAL.pose_for(core.phase, core._fuse, core._progress, core._beat, core._time))


func _run() -> void:
	out = OS.get_environment("OXENWAR_CAPTURE_DIR")
	if out.is_empty():
		push_error("set OXENWAR_CAPTURE_DIR")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out.path_join("sequence"))
	root.size = Vector2i(960, 720)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#9DB0C2")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#B9C6D6")
	environment.ambient_light_energy = 0.6
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	root.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 12.0
	ground.mesh = plane
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color("#8E8068")
	ground_material.roughness = 0.95
	ground.material_override = ground_material
	root.add_child(ground)
	camera = Camera3D.new()
	camera.current = true
	root.add_child(camera)
	core = VISUAL.new()
	core.setup("A", OS.get_environment("OXENWAR_FORCE_TOUCH") != "1")
	core.set_process(false)
	root.add_child(core)
	await process_frame

	# Armed, fuse 28, beat on (the LED is lit in every still).
	core.apply_state(_snap(true, "", 0.0, 28.0, ""))
	core._beat = 0.1
	core._settle = 1.0
	core._flash = 0.0
	core.apply_pose(VISUAL.pose_for(core.phase, core._fuse, core._progress, core._beat, core._time))
	var d := 2.6
	await _shot("front", Vector3(0, 0.5, d), Vector3(0, 0.38, 0))
	await _shot("back", Vector3(0, 0.5, -d), Vector3(0, 0.38, 0))
	await _shot("left", Vector3(-d, 0.5, 0), Vector3(0, 0.38, 0))
	await _shot("right", Vector3(d, 0.5, 0), Vector3(0, 0.38, 0))
	await _shot("top", Vector3(0.001, 3.4, 0.4), Vector3(0, 0.3, 0))
	await _shot("three_quarter", Vector3(1.9, 1.15, 2.2), Vector3(0, 0.36, 0))
	# Close-up of the screen for three fuse values.
	for fuse in [35.0, 17.0, 3.0]:
		core.apply_state(_snap(true, "", 0.0, fuse, ""))
		core._fuse = fuse
		core.apply_pose(VISUAL.pose_for(core.phase, core._fuse, core._progress, 0.1, core._time))
		await _shot("screen_%02d" % int(fuse), Vector3(0.0, 0.34, 1.05), Vector3(0, 0.3, 0.3), 36.0)
	# Life cycle frames: plant 3 s, then armed 35 -> 0, then a defuse and the defused core.
	core.apply_state(_snap(false, "plant_a", 0.0, 0.0, ""))
	var view_from := Vector3(1.7, 1.0, 2.5)
	var view_to := Vector3(0, 0.34, 0)
	camera.position = view_from
	camera.look_at(view_to)
	camera.fov = 38.0
	for i in range(int(3.0 * FPS) + 1):
		core.apply_state(_snap(false, "plant_a", float(i) / FPS, 0.0, ""))
		_step(1.0 / FPS)
		await _sequence_frame()
	core.apply_state(_snap(true, "", 0.0, 35.0, "ENERGY CORE PLANTED • SITE A"))
	for i in range(4):
		_step(1.0 / FPS)
		await _sequence_frame()
	var fuse := 35.0
	core._fuse = fuse
	while fuse > 0.0:
		core.apply_state(_snap(true, "", 0.0, fuse, ""))
		core._fuse = fuse
		_step(1.0 / FPS)
		await _sequence_frame()
		_step(1.0 - 1.0 / FPS)
		fuse -= 1.0
	core.apply_state(_snap(true, "", 0.0, 12.0, ""))
	core._fuse = 12.0
	for i in range(int(3.0 * FPS) + 1):
		core.apply_state(_snap(true, "defuse", float(i) / FPS, 12.0, ""))
		core._fuse = 12.0
		_step(1.0 / FPS)
		await _sequence_frame()
	core.apply_state(_snap(false, "", 0.0, 0.0, "ENERGY CORE DEFUSED"))
	for i in range(int(1.5 * FPS)):
		_step(1.0 / FPS)
		await _sequence_frame()
	print("CAPTURE energy core studio: %d sequence frames in %s" % [frame_index, out])
	quit(0)
