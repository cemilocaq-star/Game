extends SceneTree
const OX := preload("res://scripts/ox/ox_model.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	root.size = Vector2i(1200, 600)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#9DB4C8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -40, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	for i in range(3):
		var ox = OX.build(OX.COATS[i], Color("#2E6BD0") if i != 1 else Color("#D04A3A"))
		ox.position = Vector3(-4.2 + 4.2 * i, 0, 0)
		ox.rotation.y = -PI * 0.5 + 0.25 * i
		root.add_child(ox)
		OX.animate(ox, 0.6 + i * 1.3, 1.0 if i > 0 else 0.0)
	var crest = OX.crest(1.4)
	crest.position = Vector3(0, 3.6, 0)
	root.add_child(crest)
	cam.fov = 38.0
	cam.position = Vector3(2.0, 2.2, 10.0)
	cam.look_at(Vector3(0, 1.8, 0))
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/ox_preview.png")
	var stats := 0
	quit(0)
