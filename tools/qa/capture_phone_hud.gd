extends SceneTree
## Renders the real in-game HUD in the phone layout (and PC for comparison) to PNG files.
## OXENWAR_CAPTURE_DIR=<dir> xvfb-run godot --path . --script tools/qa/capture_phone_hud.gd

const MAIN_SCRIPT := preload("res://scripts/main.gd")
const PLAYER := preload("res://scripts/player.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	if out == "":
		out = "user://captures"
	DirAccess.make_dir_recursive_absolute(out)
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "slide", "dash", "sprint", "fire", "reload", "throw_grenade", "objective_interact"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	for touch in [true, false]:
		OS.set_environment("OXENWAR_FORCE_TOUCH", "1" if touch else "0")
		var harness := Node3D.new()
		harness.set_script(MAIN_SCRIPT)
		var player = PLAYER.new()
		root.add_child(player)
		harness.set("player", player)
		harness.set("graphics", GraphicsManager.new())
		root.add_child(harness)
		harness.call("_build_hud")
		var ui_root = harness.get("_ui_root")
		ui_root.size = Vector2(get_root().size)
		ui_root.refresh()
		for i in range(6):
			await process_frame
		await create_timer(0.3).timeout
		var image := root.get_texture().get_image()
		image.save_png("%s/hud_%s.png" % [out, "phone" if touch else "pc"])
		print("CAPTURE hud_%s %s" % ["phone" if touch else "pc", str(image.get_size())])
		# Out of breath: stamina at 12 with the exhausted lock, health at 55 (the bar turns red with a notch
		# where the sprint comes back).
		player.stamina_model.apply_server(12.0, true)
		player.health = 55.0
		harness.call("_update_hud")
		for i in range(10):
			await process_frame
		var tired := root.get_texture().get_image()
		tired.save_png("%s/hud_%s_exhausted.png" % [out, "phone" if touch else "pc"])
		print("CAPTURE hud_%s_exhausted" % ("phone" if touch else "pc"))
		harness.queue_free()
		player.queue_free()
		await process_frame
	quit(0)
