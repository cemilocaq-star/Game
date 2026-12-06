extends SceneTree
## Close-up of every soldier look in four expressions (neutral, hurt, cheer, focus) for a visual check.
## Needs a display (xvfb + software GL). Set OXENWAR_CAPTURE_DIR; writes faces_sheet.png.
## xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_faces.gd

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const OUTFITS := ["outfit_default", "outfit_runner", "outfit_neon", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel"]
const EXPRESSIONS := ["neutral", "hurt", "cheer", "focus"]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(330 * OUTFITS.size(), 270 * EXPRESSIONS.size())
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8FA3BC")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#BFC8D8")
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	world.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = float(EXPRESSIONS.size()) * 0.45
	camera.position = Vector3(float(OUTFITS.size() - 1) * 0.275, 1.55 - float(EXPRESSIONS.size() - 1) * 0.225, 6.0)
	world.add_child(camera)
	for column in range(OUTFITS.size()):
		for row in range(EXPRESSIONS.size()):
			var avatar := AVATAR.new()
			world.add_child(avatar)
			avatar.build(OUTFITS[column], Color("#4C91FF"))
			avatar.position = Vector3(float(column) * 0.55, -float(row) * 0.45, float(row) * 0.5)
			avatar.rotation.y = PI
			for frame in range(90):
				avatar.face.update(1.0 / 60.0, EXPRESSIONS[row])
			avatar.face._blink_left = 0.0
			avatar.face._until_blink = 99.0
			avatar.face.update(1.0 / 60.0, EXPRESSIONS[row])
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("faces_sheet.png"))
	print("CAPTURE faces_sheet")
	quit(0)
