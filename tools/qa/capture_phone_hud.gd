extends SceneTree
## Renders the real in-game HUD in the phone layout (touch controls on, ui scale and safe area of a 420 dpi phone)
## and in the PC layout for comparison, as PNG files. The start menu and lobby panel (open at start-up) are hidden so the PNGs show
## what a player sees in a match.
##   OXENWAR_CAPTURE_DIR=<dir> OXENWAR_ASPECT=2.1666 xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_phone_hud.gd
## OXENWAR_ASPECT is the phone's width / height (default 19.5 / 9). The PC picture is 16:9.

const PROBE := preload("res://tools/qa/touch_layout_probe.gd")
const MAIN_SCRIPT := preload("res://scripts/main.gd")
const PLAYER := preload("res://scripts/player.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	if out == "":
		out = "user://captures"
	DirAccess.make_dir_recursive_absolute(out)
	var aspect := 19.5 / 9.0
	if OS.get_environment("OXENWAR_ASPECT") != "":
		aspect = float(OS.get_environment("OXENWAR_ASPECT"))
	PROBE.ensure_actions()
	for touch in [true, false]:
		var harness: Node
		var player: Node
		if touch:
			var result: Dictionary = await PROBE.measure(self, aspect)
			harness = result.harness
			player = result.player
		else:
			OS.set_environment("OXENWAR_FORCE_TOUCH", "0")
			root.size = Vector2i(1920, 1080)
			harness = Node3D.new()
			harness.set_script(MAIN_SCRIPT)
			player = PLAYER.new()
			root.add_child(player)
			harness.set("player", player)
			harness.set("graphics", GraphicsManager.new())
			root.add_child(harness)
			harness.call("_build_hud")
			var ui_root = harness.get("_ui_root")
			ui_root.size = Vector2(root.size)
			ui_root.refresh()
		PROBE.hide_start_screens(self, harness)
		for i in range(6):
			await process_frame
		await create_timer(0.3).timeout
		var tag := "phone" if touch else "pc"
		var image := root.get_texture().get_image()
		image.save_png("%s/hud_%s.png" % [out, tag])
		print("CAPTURE hud_%s %s" % [tag, str(image.get_size())])
		# Out of breath: stamina at 12 with the exhausted lock, health at 55 (the bar turns red with a notch
		# where the sprint comes back).
		player.stamina_model.apply_server(12.0, true)
		player.health = 55.0
		harness.call("_update_hud")
		if touch:
			harness.call("_update_touch_button_states")
		for i in range(10):
			await process_frame
		root.get_texture().get_image().save_png("%s/hud_%s_exhausted.png" % [out, tag])
		print("CAPTURE hud_%s_exhausted" % tag)
		harness.queue_free()
		player.queue_free()
		await process_frame
	quit(0)
