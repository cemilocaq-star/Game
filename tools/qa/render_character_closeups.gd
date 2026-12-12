extends SceneTree
## Close-up renders of the places where mesh and texture faults show: head, chest, back and boots of every look,
## at a larger size than render_character_sheet.gd and with the same light. The figure stands still (no weapon).
##   OXENWAR_CAPTURE_DIR=/path OXENWAR_TAG=after xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/render_character_closeups.gd
## OXENWAR_ONLY=operator,scout limits the looks. Files: <dir>/<tag>_<look>_closeups.png

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const OUTFITS := {
	"operator": "outfit_default", "scout": "outfit_runner", "neon": "outfit_neon",
	"ghost": "outfit_ghost_ops", "vanguard": "outfit_iron_vanguard", "sentinel": "outfit_web_sentinel",
}
const PANEL := Vector2i(480, 480)
## [camera yaw (deg, 0 = in front), distance, camera height, look-at height, fov]
const VIEWS := [
	[28.0, 1.5, 1.62, 1.5, 30.0],
	[20.0, 1.7, 1.2, 1.02, 30.0],
	[160.0, 1.9, 1.25, 1.02, 32.0],
	[32.0, 1.7, 0.75, 0.22, 30.0],
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	var tag := OS.get_environment("OXENWAR_TAG") if OS.get_environment("OXENWAR_TAG") != "" else "after"
	DirAccess.make_dir_recursive_absolute(out)
	root.size = PANEL
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#9DB2C4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.82)
	env.ambient_light_energy = 0.85
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	scene.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 28, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	scene.add_child(sun)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.current = true
	var only := OS.get_environment("OXENWAR_ONLY").split(",", false)
	for look: String in OUTFITS:
		if not only.is_empty() and not only.has(look):
			continue
		var avatar := AVATAR.new()
		scene.add_child(avatar)
		avatar.build(OUTFITS[look], Color("#D2483A"))
		for step in 6:
			avatar.update_pose(0.1, 0.0, Vector3.ZERO, true, false, "", true, false)
			await create_timer(0.1).timeout
		var sheet := Image.create(PANEL.x * VIEWS.size(), PANEL.y, false, Image.FORMAT_RGB8)
		for index in VIEWS.size():
			var spec: Array = VIEWS[index]
			var yaw := deg_to_rad(float(spec[0]))
			camera.position = Vector3(-sin(yaw) * float(spec[1]), float(spec[2]), -cos(yaw) * float(spec[1]))
			camera.fov = float(spec[4])
			camera.look_at(Vector3(0, float(spec[3]), 0))
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, PANEL), Vector2i(PANEL.x * index, 0))
		sheet.save_png(out.path_join("%s_%s_closeups.png" % [tag, look]))
		print("CLOSEUPS ", look)
		avatar.queue_free()
		await process_frame
	quit(0)
