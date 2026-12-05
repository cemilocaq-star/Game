extends SceneTree
## Renders three weapons in every skin (weapon_skins.gd) so the finishes can be judged by eye.
## Needs a display (xvfb + software GL). Set OXENWAR_CAPTURE_DIR; writes skins_sheet.png.

const SKINS := preload("res://scripts/weapon_skins.gd")
const MODEL := preload("res://scripts/weapon_model.gd")
var WEAPONS: Array = ["assault_rifle", "pump_shotgun", "pistol"]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	# OXENWAR_SKIN_WEAPON=<id> renders just that weapon, larger.
	var only := OS.get_environment("OXENWAR_SKIN_WEAPON")
	if not only.is_empty():
		WEAPONS = [only]
	DirAccess.make_dir_recursive_absolute(out)
	var skin_ids: Array = [""] + Array(SKINS.ORDER)
	var columns := skin_ids.size()
	root.size = Vector2i(220 * columns, 540 if only.is_empty() else 260)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#2A3140")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.85, 0.95)
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	world.add_child(sun)
	var spacing := 1.0
	for row in range(WEAPONS.size()):
		for column in range(columns):
			var weapon := MODEL.build(WEAPONS[row], Color.WHITE, str(skin_ids[column]))
			weapon.position = Vector3(0.0, 0.0 - float(row) * 0.55, (float(column) - float(columns - 1) * 0.5) * -spacing)
			world.add_child(weapon)
			if row == 0:
				var label := Label3D.new()
				label.text = SKINS.skin_name(str(skin_ids[column])) if column > 0 else "STANDARD"
				label.font_size = 28
				label.pixel_size = 0.004
				label.position = Vector3(0.0, 0.32, 0.0)
				label.rotation_degrees = Vector3(0, 90, 0)
				weapon.add_child(label)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.5 if only.is_empty() else 0.9
	camera.position = Vector3(2.0, -0.5 if only.is_empty() else 0.0, 0.0)
	camera.rotation_degrees = Vector3(0, 90, 0)
	world.add_child(camera)
	camera.make_current()
	for frame in range(6):
		await process_frame
	root.get_texture().get_image().save_png(out.path_join("skins_sheet.png"))
	quit()
