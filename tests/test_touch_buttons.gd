extends SceneTree
## Phone buttons: translucent at rest so the scene shows through, solid under a finger, dim (passive) when their
## action would be refused for lack of stamina but still pressable, and all drawn from one icon set.

const PROBE := preload("res://tools/qa/touch_layout_probe.gd")
const ICONS := preload("res://scripts/ui/ui_icons.gd")
const MAIN_SCRIPT := preload("res://scripts/main.gd")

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
	var result: Dictionary = await PROBE.measure(self, 20.0 / 9.0)
	var harness: Node = result.harness
	var player = result.player
	var ui_root = result.ui_root
	var buttons: Array = []
	for button_name in ["Touch_fire", "Touch_jump", "Touch_reload", "Touch_slide", "Touch_weapon_next"]:
		var button := ui_root.find_child(button_name, true, false) as Button
		_check(button != null, "%s exists" % button_name)
		if button != null:
			buttons.append(button)

	for button in buttons:
		_check(button.rest_opacity <= 0.7 and button.rest_opacity >= 0.4, "%s rests translucent (%.2f)" % [button.name, button.rest_opacity])
		var rest: float = button.plate_alpha(0.86)
		button.touch_down = true
		var pressed: float = button.plate_alpha(0.86)
		button.touch_down = false
		_check(rest < 0.6 and pressed > rest + 0.2, "%s fills up under a finger (%.2f -> %.2f)" % [button.name, rest, pressed])
		_check(not button.icon_name.is_empty() and ICONS.has(button.icon_name), "%s uses an icon from the shared set (%s)" % [button.name, button.icon_name])
		_check(not button.passive, "%s is active at full stamina" % button.name)

	var slide: Button = ui_root.find_child("Touch_slide", true, false)
	var jump: Button = ui_root.find_child("Touch_jump", true, false)
	var fire: Button = ui_root.find_child("Touch_fire", true, false)
	var reload: Button = ui_root.find_child("Touch_reload", true, false)

	player.stamina_model.value = 5.0
	harness.call("_update_touch_button_states")
	_check(slide.passive and jump.passive, "Slide and Jump go passive at 5 stamina")
	_check(not fire.passive and not reload.passive, "Fire and Reload never go passive for stamina")
	player.stamina_model.value = 10.0
	harness.call("_update_touch_button_states")
	_check(slide.passive and not jump.passive, "at 10 stamina Slide is passive (costs 12) and Jump is not (costs 8)")
	player.stamina_model.value = 80.0
	harness.call("_update_touch_button_states")
	_check(not slide.passive and not jump.passive, "both come back when stamina recovers")

	# A passive button is dimmer but still sends its action: the server decides.
	player.stamina_model.value = 0.0
	harness.call("_update_touch_button_states")
	_check(slide.passive, "Slide is passive with an empty bar")
	slide.button_down.emit()
	_check(Input.is_action_pressed("slide"), "a passive Slide button still presses its action")
	slide.button_up.emit()
	_check(not Input.is_action_pressed("slide"), "and releases it")

	player.is_dead = true
	harness.call("_update_touch_button_states")
	_check(not slide.passive and not jump.passive, "while dead nothing is shown as passive")
	player.is_dead = false

	result.harness.queue_free()
	result.player.queue_free()
	await process_frame
	if failures.is_empty():
		print("PASS: %d phone button checks" % checks)
		quit(0)
	else:
		quit(1)
