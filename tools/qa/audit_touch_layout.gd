extends SceneTree
## Phone layout audit: builds the real in-game HUD with the touch controls for the common phone aspect ratios
## (see touch_layout_probe.gd) and prints where every control sits (logical pixels), which ones leave the
## screen, which overlap each other or the HUD, and the gap and edge margin of the touch controls.
## Optionally saves a PNG per ratio.
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/audit_touch_layout.gd

const PROBE := preload("res://tools/qa/touch_layout_probe.gd")
const RATIOS := {"4:3": 4.0 / 3.0, "3:2": 1.5, "16:9": 16.0 / 9.0, "18:9": 2.0, "19.5:9": 19.5 / 9.0, "20:9": 20.0 / 9.0, "21:9": 21.0 / 9.0}
## The grenade chip is a child of the weapon card by design (a tap target inside the card), not a collision.
const INTENDED := [["GrenadeButton", "WeaponCard"]]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	var only := OS.get_environment("OXENWAR_RATIOS")  # e.g. "3:2,4:3"; empty = all
	for label in RATIOS.keys():
		if only != "" and not (label in only.split(",")):
			continue
		var result: Dictionary = await PROBE.measure(self, RATIOS[label])
		var view: Rect2 = result.view
		var touch: Array = result.touch
		var hud: Array = result.hud
		print("AUDIT ", label, " content=", view.size, " ui_scale=%.3f" % float(result.ui_scale))
		for item in touch:
			var r: Rect2 = item.rect
			print("  TOUCH %-34s pos=(%.0f,%.0f) size=(%.0f,%.0f) edge_margin=%.0f%s" % [item.name, r.position.x, r.position.y, r.size.x, r.size.y, PROBE.edge_margin(r, view), "" if view.encloses(r) else "  OFFSCREEN"])
		var problems := 0
		var min_gap := 9999.0
		for i in range(touch.size()):
			for j in range(i + 1, touch.size()):
				min_gap = minf(min_gap, PROBE.gap(touch[i].rect, touch[j].rect))
				if (touch[i].rect as Rect2).intersects(touch[j].rect):
					problems += 1
					print("  OVERLAP touch/touch: ", touch[i].name, " x ", touch[j].name)
		for item in touch:
			for h in hud:
				if [item.name, h.name] in INTENDED:
					continue
				if (item.rect as Rect2).intersects(h.rect):
					problems += 1
					print("  OVERLAP touch/hud: ", item.name, " x ", h.name)
		print("  SUMMARY ", label, " overlaps=", problems, " min_gap_between_touch=%.1f" % min_gap)
		if out != "":
			DirAccess.make_dir_recursive_absolute(out)
			# The menu and lobby panel open over the screen at start-up; in a match they are closed. Hide it so the PNG shows
			# the layout a player sees while playing (measurements above are unaffected: it is not a touch control).
			PROBE.hide_start_screens(self, result.harness)
			for i in range(3):
				await process_frame
			root.get_texture().get_image().save_png("%s/touch_%s.png" % [out, label.replace(":", "x")])
			if label == "19.5:9":
				# The same screen with the Fire thumb down and too little stamina for Slide and Jump.
				var ui_root = result.ui_root
				result.player.stamina_model.value = 4.0
				result.harness.call("_update_touch_button_states")
				var fire: Button = ui_root.find_child("Touch_fire", true, false)
				fire.touch_down = true
				fire.set("_press", 1.0)
				fire.queue_redraw()
				for i in range(3):
					await process_frame
				root.get_texture().get_image().save_png("%s/touch_states_%s.png" % [out, label.replace(":", "x")])
		result.harness.queue_free()
		result.player.queue_free()
		await process_frame
	quit(0)
