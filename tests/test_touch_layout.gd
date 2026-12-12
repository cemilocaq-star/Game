extends SceneTree
## Touch controls on phones and tablets (4:3, 3:2, 16:9, 18:9, 19.5:9, 20:9, 21:9, each also with a notch / gesture inset):
## nothing leaves the screen, every touch control keeps its distance from the edge and from the others, nothing
## overlaps the HUD, the compact health/stamina panel keeps its size, and the sizes are comfortable to tap.

const PROBE := preload("res://tools/qa/touch_layout_probe.gd")
const GAME_HUD := preload("res://scripts/ui/game_hud.gd")
const WEAPON_CATALOG := preload("res://scripts/weapon_catalog.gd")
const RATIOS := {"4:3": 4.0 / 3.0, "3:2": 1.5, "16:9": 16.0 / 9.0, "18:9": 2.0, "19.5:9": 19.5 / 9.0, "20:9": 20.0 / 9.0, "21:9": 21.0 / 9.0}
const EXPECTED := ["StandoffStyleMovementJoystick", "Touch_fire", "Touch_jump", "TouchAimButton", "Touch_reload", "Touch_slide", "Touch_weapon_next", "EmoteButton"]
const MIN_TARGET := 52.0 ## logical pixels, about 0.30 inch at the reference phone
const VITALS_SIZE := Vector2(172.0, 40.0)

var failures: Array[String] = []
var checks := 0


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var edge: float = GAME_HUD.TOUCH_EDGE
	var min_gap: float = GAME_HUD.TOUCH_GAP
	for label in RATIOS.keys():
		for inset in [Vector2.ZERO, Vector2(24.0, 0.0)]:
			var tag := "%s%s" % [label, " +notch" if inset != Vector2.ZERO else ""]
			var result: Dictionary = await PROBE.measure(self, RATIOS[label], inset)
			var view: Rect2 = result.view
			var touch: Array = result.touch
			var hud: Array = result.hud
			var names: Array = []
			for item in touch:
				names.append(item.name)
			for expected in EXPECTED:
				_check(expected in names, "%s: %s exists on the phone layout" % [tag, expected])
			for item in touch:
				var r: Rect2 = item.rect
				_check(view.encloses(r), "%s: %s stays on screen %s" % [tag, item.name, str(r)])
				_check(PROBE.edge_margin(r, view) >= edge - 0.5, "%s: %s keeps %.0f px from the edge (%.1f)" % [tag, item.name, edge, PROBE.edge_margin(r, view)])
				var smallest := minf(r.size.x, r.size.y)
				_check(smallest >= MIN_TARGET or item.name == "StandoffStyleMovementJoystick", "%s: %s is a comfortable target (%.0f px)" % [tag, item.name, smallest])
			for i in range(touch.size()):
				for j in range(i + 1, touch.size()):
					var distance: float = PROBE.gap(touch[i].rect, touch[j].rect)
					_check(distance >= min_gap - 0.5, "%s: %s and %s are %.1f px apart (want %.0f)" % [tag, touch[i].name, touch[j].name, distance, min_gap])
			for item in touch:
				for h in hud:
					if item.name == "GrenadeButton" and h.name == "WeaponCard":
						continue # the chip is part of the weapon card
					# Not only "no overlap": a thumb needs a gap between a button and the weapon card too.
					if h.name == "WeaponCard":
						_check(PROBE.gap(item.rect, h.rect) >= min_gap - 0.5, "%s: %s keeps %.0f px from the weapon card (%.1f)" % [tag, item.name, min_gap, PROBE.gap(item.rect, h.rect)])
					_check(not (item.rect as Rect2).intersects(h.rect), "%s: %s does not cover the HUD part %s" % [tag, item.name, h.name])
			var vitals = _find(hud, "VitalsPanel")
			_check(vitals != null and (vitals.rect as Rect2).size.is_equal_approx(VITALS_SIZE), "%s: the health/stamina panel is still %s" % [tag, str(VITALS_SIZE)])
			# The two thumbs: the joystick is on the left third, the action cluster on the right half.
			var stick = _find(touch, "StandoffStyleMovementJoystick")
			var fire = _find(touch, "Touch_fire")
			if stick != null and fire != null:
				_check((stick.rect as Rect2).end.x < view.size.x * 0.34, "%s: the joystick stays in the left third" % tag)
				_check((fire.rect as Rect2).position.x > view.size.x * 0.5, "%s: Fire stays in the right half" % tag)
			# The look area is everything right of 38 % that no button covers: it must stay large.
			var covered := 0.0
			for item in touch:
				var r: Rect2 = item.rect
				var left_edge := maxf(r.position.x, view.size.x * 0.38)
				if r.end.x > left_edge:
					covered += (r.end.x - left_edge) * r.size.y
			var look_area := (view.size.x * 0.62) * view.size.y
			_check(covered / look_area < 0.2, "%s: buttons cover %.0f %% of the look area (limit 20)" % [tag, 100.0 * covered / look_area])
			# The narrow weapon card must still show every weapon's name and role without clipping.
			var main = result.harness
			for weapon_id in WEAPON_CATALOG.ORDER:
				for pair in [[main.equipped_weapon_label, WEAPON_CATALOG.display_name(weapon_id)], [main.weapon_role_label, WEAPON_CATALOG.role(weapon_id).to_upper()]]:
					var name_label: Label = pair[0]
					var text: String = pair[1]
					var width := name_label.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.get_theme_font_size("font_size")).x
					_check(width <= name_label.size.x, "%s: '%s' fits the weapon card (%.0f of %.0f px)" % [tag, text, width, name_label.size.x])
			result.harness.queue_free()
			result.player.queue_free()
			await process_frame
	if failures.is_empty():
		print("PASS: %d touch layout checks on 7 aspect ratios" % checks)
		quit(0)
	else:
		quit(1)


func _find(items: Array, item_name: String):
	for item in items:
		if item.name == item_name:
			return item
	return null
