extends SceneTree
## Lines up the six soldier looks for a visual check: standing with a rifle, running, from the front and the side.
## Needs a display (xvfb + software GL). Set OXENWAR_CAPTURE_DIR.
## xvfb-run -a godot --path . --script tools/qa/capture_soldiers.gd

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const OUTFITS := ["outfit_default", "outfit_runner", "outfit_neon", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel"]

var output := ""


func _initialize() -> void:
	call_deferred("_run")


func _save(shot_name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(output.path_join(shot_name + ".png"))
	print("CAPTURE " + shot_name)


func _run() -> void:
	output = OS.get_environment("OXENWAR_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1500, 700)
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#9DB2C4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.74, 0.8)
	env.ambient_light_energy = 0.8
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	scene.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.shadow_enabled = true
	scene.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 12)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("#8E8573")
	floor_mesh.material_override = floor_mat
	scene.add_child(floor_mesh)
	var team_colors := [Color("#3F6FD6"), Color("#D2483A")]
	var avatars: Array = []
	for i in OUTFITS.size():
		var avatar = AVATAR.new()
		scene.add_child(avatar)
		avatar.build(OUTFITS[i], team_colors[i % 2])
		avatar.position = Vector3((float(i) - 2.5) * 1.6, 0.0, 0.0)
		avatar.rotation.y = PI # face the camera
		avatar.set_weapon("assault_rifle", Color("#8CEEFF"), "")
		avatars.append(avatar)
	var camera := Camera3D.new()
	camera.fov = 38.0
	scene.add_child(camera)
	camera.current = true
	camera.position = Vector3(0, 1.1, -7.0)
	camera.look_at(Vector3(0, 0.9, 0))
	camera.rotation.y = 0.0
	camera.position = Vector3(0, 1.15, 7.5)
	camera.look_at(Vector3(0, 0.95, 0))
	# Standing, aiming.
	for avatar in avatars:
		avatar.update_pose(0.1, 0.0, Vector3.ZERO, true, false, "", true, false)
	await create_timer(0.5).timeout
	for avatar in avatars:
		avatar.update_pose(0.1, 0.0, Vector3.ZERO, true, false, "", true, false)
	await _save("soldiers_idle_front")
	# Running.
	for step in 14:
		for avatar in avatars:
			avatar.update_pose(0.05, 6.0, Vector3(0, 0, -6.0), true, false, "", true, false)
		await create_timer(0.05).timeout
	await _save("soldiers_run_front")
	# Side view.
	camera.position = Vector3(8.5, 1.15, 0)
	camera.look_at(Vector3(0, 0.95, 0))
	for avatar in avatars:
		avatar.position = Vector3(0, 0, (float(avatars.find(avatar)) - 2.5) * 1.6)
		avatar.update_pose(0.1, 0.0, Vector3.ZERO, true, false, "", true, false)
	await create_timer(0.4).timeout
	await _save("soldiers_side")
	quit(0)
