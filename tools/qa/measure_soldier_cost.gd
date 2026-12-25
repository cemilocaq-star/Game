extends SceneTree
## Render cost of soldiers: 12 of them (two of each look) in front of one camera, software GL, no map.
## Prints draw calls, objects and primitives for the frame (not device frame time).
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/measure_soldier_cost.gd

const AVATAR := preload("res://scripts/skeletal_avatar.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0, 1.4, float(OS.get_environment("OXENWAR_DISTANCE") if OS.get_environment("OXENWAR_DISTANCE") != "" else "6"))
	camera.current = true
	var light := DirectionalLight3D.new()
	light.shadow_enabled = false
	world.add_child(light)
	var outfits := ["outfit_default", "outfit_runner", "outfit_neon", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel"]
	var parts := 0
	for i in range(12):
		var avatar := AVATAR.new()
		world.add_child(avatar)
		avatar.build(outfits[i % 6], Color.RED)
		avatar.position = Vector3((i - 5.5) * 0.55, 0, 0)
	for i in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	print("SOLDIERS draw_calls=%d objects=%d primitives=%d" % [
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
	quit(0)
