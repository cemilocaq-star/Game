extends SceneTree
## Character evidence renders: for each of the six looks the front, 3/4, side and back views, a face close-up and
## an in-game shot (running with a rifle, third-person camera distance), plus one contact sheet per look.
## Needs a display (xvfb + software GL).
##   OXENWAR_CAPTURE_DIR=/path OXENWAR_TAG=after xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/render_character_sheet.gd
## OXENWAR_ONLY=operator,scout limits the looks.
## Files: <dir>/<tag>_<look>_<view>.png and <dir>/<tag>_<look>_sheet.png

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const OUTFITS := {
	"operator": "outfit_default", "scout": "outfit_runner", "neon": "outfit_neon",
	"ghost": "outfit_ghost_ops", "vanguard": "outfit_iron_vanguard", "sentinel": "outfit_web_sentinel",
}
const PANEL := Vector2i(360, 540)
## view -> [camera yaw (deg, 0 = in front of the figure), distance, camera height, look-at height, fov]
const VIEWS := {
	"front": [0.0, 3.4, 1.0, 0.88, 34.0],
	"three_quarter": [38.0, 3.4, 1.0, 0.88, 34.0],
	"side": [90.0, 3.4, 1.0, 0.88, 34.0],
	"back": [180.0, 3.4, 1.0, 0.88, 34.0],
	"face": [14.0, 1.15, 1.58, 1.5, 30.0],
}

var _out := ""
var _tag := "after"
var _scene: Node3D
var _camera: Camera3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_out = OS.get_environment("OXENWAR_CAPTURE_DIR")
	if OS.get_environment("OXENWAR_TAG") != "":
		_tag = OS.get_environment("OXENWAR_TAG")
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = PANEL
	_scene = Node3D.new()
	root.add_child(_scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#9DB2C4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.82)
	env.ambient_light_energy = 0.85
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_scene.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 28, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	_scene.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color("#8E8573")
	ground_material.roughness = 0.95
	ground.material_override = ground_material
	_scene.add_child(ground)
	_camera = Camera3D.new()
	_scene.add_child(_camera)
	_camera.current = true

	var only := OS.get_environment("OXENWAR_ONLY").split(",", false)
	for look: String in OUTFITS:
		if not only.is_empty() and not only.has(look):
			continue
		var avatar := AVATAR.new()
		_scene.add_child(avatar)
		avatar.build(OUTFITS[look], Color("#D2483A"))
		avatar.set_weapon("assault_rifle", Color("#8CEEFF"), "")
		for step in 5:
			avatar.update_pose(0.1, 0.0, Vector3.ZERO, true, false, "", true, false)
			await create_timer(0.1).timeout
		var panels: Array[Image] = []
		for view: String in VIEWS:
			await _aim_camera(VIEWS[view])
			panels.append(await _shot("%s_%s_%s" % [_tag, look, view]))
		# In-game: running with the rifle raised, third-person distance and angle.
		for step in 16:
			avatar.update_pose(0.05, 6.0, Vector3(0, 0, -6.0), true, false, "", true, false)
			await create_timer(0.04).timeout
		await _aim_camera([30.0, 4.2, 1.5, 0.95, 40.0])
		panels.append(await _shot("%s_%s_gameplay" % [_tag, look]))
		var sheet := Image.create(PANEL.x * panels.size(), PANEL.y, false, Image.FORMAT_RGB8)
		for i in panels.size():
			sheet.blit_rect(panels[i], Rect2i(Vector2i.ZERO, PANEL), Vector2i(PANEL.x * i, 0))
		sheet.save_png(_out.path_join("%s_%s_sheet.png" % [_tag, look]))
		avatar.queue_free()
		await process_frame
	print("RENDER DONE ", _out)
	quit(0)


func _aim_camera(spec: Array) -> void:
	var yaw := deg_to_rad(float(spec[0]))
	var distance := float(spec[1])
	# The figure faces -Z, so the camera in front of it sits on -Z (yaw 0); positive yaw walks round to its left.
	_camera.position = Vector3(-sin(yaw) * distance, float(spec[2]), -cos(yaw) * distance)
	_camera.fov = float(spec[4])
	_camera.look_at(Vector3(0, float(spec[3]), 0))
	await process_frame


func _shot(shot_name: String) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.save_png(_out.path_join(shot_name + ".png"))
	print("SHOT ", shot_name)
	return image
