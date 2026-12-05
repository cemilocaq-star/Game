extends SceneTree
## Phone controls: several fingers must work at the same time. Godot only turns the first finger into mouse
## events, so the HUD buttons read their own touch events (IconButton.multitouch). This sends real
## InputEventScreenTouch events (and the emulated mouse event of the first finger) to the buttons.

const ICON_BUTTON := preload("res://scripts/ui/icon_button.gd")
const MAIN_SCRIPT := preload("res://scripts/main.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, text: String) -> void:
	if ok:
		print("PASS: ", text)
	else:
		failures.append(text)
		print("FAIL: ", text)


func _touch(index: int, pressed: bool, position: Vector2) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = position
	return event


func _run() -> void:
	var holder := Control.new()
	holder.size = Vector2(800, 400)
	root.add_child(holder)
	var fire := ICON_BUTTON.new()
	var jump := ICON_BUTTON.new()
	for button in [fire, jump]:
		button.multitouch = true
		button.size = Vector2(100, 100)
		holder.add_child(button)
	var log: Array[String] = []
	fire.button_down.connect(func(): log.append("fire_down"))
	fire.button_up.connect(func(): log.append("fire_up"))
	jump.button_down.connect(func(): log.append("jump_down"))
	jump.pressed.connect(func(): log.append("jump_pressed"))

	# Finger 0 is on the move stick (not a button). Finger 1 presses fire, finger 2 presses jump: both count.
	fire._gui_input(_touch(1, true, Vector2(50, 50)))
	jump._gui_input(_touch(2, true, Vector2(50, 50)))
	_check(log == ["fire_down", "jump_down"], "two fingers press two buttons at the same time (%s)" % str(log))
	_check(fire.touch_down and jump.touch_down, "both buttons stay held while both fingers are down")
	fire._gui_input(_touch(1, false, Vector2(50, 50)))
	_check(not fire.touch_down and jump.touch_down, "lifting one finger releases only its button")
	jump._gui_input(_touch(2, false, Vector2(50, 50)))
	_check(log.has("jump_pressed"), "a finger released on the button is a press")

	# Sliding off the button before lifting cancels the press (no accidental tap).
	log.clear()
	jump._gui_input(_touch(3, true, Vector2(50, 50)))
	jump._gui_input(_touch(3, false, Vector2(400, 50)))
	_check(log == ["jump_down"], "a finger lifted away from the button is not a press (%s)" % str(log))

	# A second finger cannot take over a button that is already held.
	log.clear()
	fire._gui_input(_touch(4, true, Vector2(50, 50)))
	fire._gui_input(_touch(5, true, Vector2(50, 50)))
	fire._gui_input(_touch(5, false, Vector2(50, 50)))
	_check(fire.touch_down and log == ["fire_down"], "only the first finger owns a held button (%s)" % str(log))
	fire._gui_input(_touch(4, false, Vector2(50, 50)))
	_check(not fire.touch_down, "the owner finger releases it")

	# The emulated mouse event of the first finger must not be handled a second time by the Button.
	var emulated := InputEventMouseButton.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.pressed = true
	emulated.position = Vector2(50, 50)
	log.clear()
	fire._gui_input(emulated)
	_check(log.is_empty(), "emulated mouse events from touch are swallowed")

	# Dragging on a held button reports the slide (turn the view while firing).
	var drags: Array[Vector2] = []
	fire.touch_dragged.connect(func(relative: Vector2, _speed: float): drags.append(relative))
	fire._gui_input(_touch(6, true, Vector2(50, 50)))
	var drag := InputEventScreenDrag.new()
	drag.index = 6
	drag.relative = Vector2(7, -3)
	drag.velocity = Vector2(300, 0)
	fire._gui_input(drag)
	var other := InputEventScreenDrag.new()
	other.index = 9
	other.relative = Vector2(50, 50)
	fire._gui_input(other)
	_check(drags == [Vector2(7, -3)], "only the owner finger's slide is reported (%s)" % str(drags))
	fire.release()
	_check(not fire.touch_down, "release() clears a held finger")

	# A normal button keeps the standard behaviour (menus, scrolling).
	var plain := ICON_BUTTON.new()
	plain.size = Vector2(100, 100)
	holder.add_child(plain)
	var plain_log: Array[String] = []
	plain.button_down.connect(func(): plain_log.append("down"))
	plain._gui_input(_touch(1, true, Vector2(50, 50)))
	_check(plain_log.is_empty(), "buttons without multitouch ignore the touch path (menus unchanged)")

	# Sprint from the stick edge and dash from a double tap on Jump.
	for action in ["move_left", "move_right", "move_forward", "move_back", "sprint", "dash"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		Input.action_release(action)
	var harness := Node3D.new()
	harness.set_script(MAIN_SCRIPT)
	harness.call("_set_mobile_move_input", Vector2(0.0, -0.5))
	_check(not Input.is_action_pressed("sprint"), "half stick is a walk")
	harness.call("_set_mobile_move_input", Vector2(0.0, -0.97))
	_check(Input.is_action_pressed("sprint"), "stick pushed to the edge forward sprints")
	harness.call("_set_mobile_move_input", Vector2(0.97, 0.0))
	_check(not Input.is_action_pressed("sprint"), "edge sideways does not sprint")
	harness.call("_set_mobile_move_input", Vector2(0.0, -0.97))
	harness.call("_set_mobile_move_input", Vector2.ZERO)
	_check(not Input.is_action_pressed("sprint"), "letting go of the stick stops the sprint")
	root.add_child(harness)
	harness.call("_on_touch_jump_down")
	_check(not Input.is_action_pressed("dash"), "one jump tap is no dash")
	harness.call("_on_touch_jump_down")
	_check(Input.is_action_pressed("dash"), "a double tap on Jump dashes")

	if failures.is_empty():
		print("MULTITOUCH TEST PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
