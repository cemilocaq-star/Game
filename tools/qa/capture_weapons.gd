extends SceneTree
## Renders every weapon from the side with its markers (grip red, foregrip green, muzzle blue, sight
## line yellow) so the catalog fractions can be checked by eye. Needs a display (xvfb + software GL).
## Set OXENWAR_CAPTURE_DIR; writes weapons_side.png and weapons_top.png.

const CATALOG := preload("res://scripts/weapon_catalog.gd")
const MODEL := preload("res://scripts/weapon_model.gd")

func _initialize() -> void:
	call_deferred("_run")

func _dot(parent: Node3D, position: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.012
	sphere.height = 0.024
	mesh.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	mesh.material_override = material
	mesh.position = position
	parent.add_child(mesh)

func _shot(name: String, top: bool) -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1500, 520)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#2A3140")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 0.9
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	world.add_child(sun)
	var count := CATALOG.ORDER.size()
	for index in range(count):
		var id: String = CATALOG.ORDER[index]
		var weapon := MODEL.build(id)
		weapon.position = Vector3(0.0, 0.55 if index < 5 else -0.35, 0.0)
		weapon.position.z = 1.35 - float(index % 5) * 1.3 - 0.0
		world.add_child(weapon)
		_dot(weapon, Vector3.ZERO, Color.RED)
		_dot(weapon, (weapon.get_node("ForeGrip") as Node3D).position, Color.GREEN)
		_dot(weapon, (weapon.get_node("Muzzle") as Node3D).position, Color.DODGER_BLUE)
		_dot(weapon, (weapon.get_node("SightLine") as Node3D).position, Color.YELLOW)
		var label := Label3D.new()
		label.text = id
		label.font_size = 40
		label.pixel_size = 0.004
		label.position = Vector3(0.0, -0.3, 0.0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		weapon.add_child(label)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.2
	camera.far = 50.0
	world.add_child(camera)
	if top:
		camera.position = Vector3(0.0, 8.0, -1.25)
		camera.rotation_degrees = Vector3(-90, 0, 0)
	else:
		camera.position = Vector3(8.0, 0.1, -1.25)
		camera.rotation_degrees = Vector3(0, 90, 0)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("CAPTURE " + name)
	world.queue_free()
	await process_frame

func _run() -> void:
	await _shot("weapons_side", false)
	quit(0)
