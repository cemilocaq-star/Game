extends SceneTree
## Phone look: the left thumb moves (joystick), the right thumb looks, at the same time. One finger owns the
## look until it lifts, a drag over the joystick area does not turn the view, releasing the joystick does not
## stop the look, and a stray huge drag event cannot snap the camera.

const PLAYER := preload("res://scripts/player.gd")
const MAIN_SCRIPT := preload("res://scripts/main.gd")
const LOOK := preload("res://scripts/look_control.gd")

var failures: Array[String] = []
var checks := 0


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _drag(index: int, position: Vector2, relative: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	event.relative = relative
	event.velocity = relative * 60.0
	return event


func _lift(index: int) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = false
	return event


func _run() -> void:
	for action in ["move_left", "move_right", "move_forward", "move_back"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		Input.action_release(action)
	var player = PLAYER.new()
	root.add_child(player)
	await process_frame
	await process_frame
	var width: float = player.get_viewport().get_visible_rect().size.x
	var look_x := width * 0.75
	var stick_x := width * 0.1

	# --- the right thumb turns the view -----------------------------------------------------------------
	var yaw_before: float = player.rotation.y
	player._unhandled_input(_drag(1, Vector2(look_x, 300.0), Vector2(40.0, 0.0)))
	var turned := absf(player.rotation.y - yaw_before)
	_check(turned > 0.001, "a drag in the look area turns the view (%.4f rad)" % turned)

	# --- joystick and look at once ----------------------------------------------------------------------
	var harness := Node3D.new()
	harness.set_script(MAIN_SCRIPT)
	harness.call("_set_mobile_move_input", Vector2(0.0, -1.0))
	_check(Input.is_action_pressed("move_forward"), "the joystick holds forward")
	yaw_before = player.rotation.y
	for step in range(10):
		player._unhandled_input(_drag(1, Vector2(look_x + step * 4.0, 300.0), Vector2(4.0, 0.0)))
	_check(Input.is_action_pressed("move_forward"), "forward stays held while the look finger drags")
	_check(absf(player.rotation.y - yaw_before) > 0.001, "the view keeps turning while the joystick is held")

	# --- a second finger in the look area does not double the speed -------------------------------------
	yaw_before = player.rotation.y
	player._unhandled_input(_drag(1, Vector2(look_x, 300.0), Vector2(20.0, 0.0)))
	var one_finger := absf(player.rotation.y - yaw_before)
	yaw_before = player.rotation.y
	player._unhandled_input(_drag(2, Vector2(look_x + 60.0, 320.0), Vector2(20.0, 0.0)))
	_check(is_zero_approx(player.rotation.y - yaw_before), "a second finger in the look area is ignored while the first one is down")
	_check(one_finger > 0.0, "the owning finger keeps working")
	player._unhandled_input(_lift(1))
	yaw_before = player.rotation.y
	player._unhandled_input(_drag(2, Vector2(look_x + 60.0, 320.0), Vector2(20.0, 0.0)))
	_check(absf(player.rotation.y - yaw_before) > 0.001, "when the first finger lifts the next one takes over")
	player._unhandled_input(_lift(2))

	# --- releasing the joystick does not touch the look --------------------------------------------------
	harness.call("_set_mobile_move_input", Vector2.ZERO)
	_check(not Input.is_action_pressed("move_forward"), "releasing the joystick releases forward")
	yaw_before = player.rotation.y
	player._unhandled_input(_drag(3, Vector2(look_x, 300.0), Vector2(30.0, 0.0)))
	_check(absf(player.rotation.y - yaw_before) > 0.001, "the look still works after the joystick is released")
	player._unhandled_input(_lift(3))

	# --- the joystick area is not a look area ------------------------------------------------------------
	yaw_before = player.rotation.y
	player._unhandled_input(_drag(4, Vector2(stick_x, 400.0), Vector2(60.0, 0.0)))
	_check(is_zero_approx(player.rotation.y - yaw_before), "a drag over the joystick area does not turn the view")

	# --- no snap from a stray event ---------------------------------------------------------------------
	player._unhandled_input(_lift(4))
	yaw_before = player.rotation.y
	player._unhandled_input(_drag(5, Vector2(look_x, 300.0), Vector2(4000.0, 0.0)))
	var snap := absf(wrapf(player.rotation.y - yaw_before, -PI, PI))
	_check(snap <= LOOK.MAX_TOUCH_TURN + 0.0001, "a 4000 px stray drag turns at most %.2f rad (%.3f)" % [LOOK.MAX_TOUCH_TURN, snap])
	var capped: Vector2 = LOOK.touch_turn(Vector2(5000.0, -5000.0), 9000.0, 0.003, 1.0, 1.0, 1.0, 1.0)
	_check(capped.length() <= LOOK.MAX_TOUCH_TURN + 0.0001, "the look maths caps one event (%.3f rad)" % capped.length())
	var normal: Vector2 = LOOK.touch_turn(Vector2(10.0, 0.0), 600.0, 0.003, 1.0, 0.0, 1.0, 1.0)
	_check(normal.length() < LOOK.MAX_TOUCH_TURN * 0.5, "an ordinary drag is far below the cap (%.4f rad)" % normal.length())
	player._unhandled_input(_lift(5))

	harness.free()
	player.queue_free()
	await process_frame
	if failures.is_empty():
		print("PASS: %d touch look checks" % checks)
		quit(0)
	else:
		quit(1)
