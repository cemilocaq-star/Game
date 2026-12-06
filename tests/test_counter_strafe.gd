extends SceneTree
## Stage 3 game feel: counter-strafing (stopping fast by tapping the opposite direction), the smooth movement
## accuracy curve and the fixed recoil pattern. Asserts absolute numbers, not only "greater than".

const MOVE := preload("res://scripts/character_movement.gd")
const FEEL := preload("res://scripts/weapon_feel.gd")
const DT := 1.0 / 60.0

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	_test_counter_strafe()
	_test_counter_strafe_is_ground_only()
	_test_accuracy_curve()
	_test_recoil_pattern()
	if failures.is_empty():
		print("PASS: counter-strafe braking, smooth accuracy curve and fixed recoil pattern")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


## Seconds until the horizontal speed is under `limit`, or -1.0 when it never gets there within 2 s.
func _time_to_speed_under(start: Vector2, direction: Vector2, limit: float) -> float:
	var velocity := start
	for frame in range(120):
		velocity = MOVE.step_horizontal(velocity, direction, 6.0, true, false, false, DT)
		if velocity.length() < limit:
			return float(frame + 1) * DT
	return -1.0


func _test_counter_strafe() -> void:
	var run := Vector2(6.0, 0.0)
	var tap := _time_to_speed_under(run, Vector2(-1.0, 0.0), FEEL.SETTLED_SPEED)
	var release := _time_to_speed_under(run, Vector2.ZERO, FEEL.SETTLED_SPEED)
	_check(tap > 0.0 and tap <= 0.1, "tapping the opposite direction stops a full run within 0.1 s (took %.3f s)" % tap)
	_check(release >= 0.2, "just letting go still takes the old slow friction stop, >= 0.2 s (took %.3f s)" % release)
	var sprint := _time_to_speed_under(Vector2(9.0, 0.0), Vector2(-1.0, 0.0), FEEL.SETTLED_SPEED)
	_check(sprint > 0.0 and sprint <= 0.14, "a sprint is also stopped quickly (took %.3f s)" % sprint)
	# Sideways input is not braking: a 6 m/s run with a sideways key loses speed at the plain acceleration only.
	var side := MOVE.step_horizontal(run, Vector2(0.0, 1.0), 6.0, true, false, false, 0.1)
	_check(is_equal_approx(side.x, 6.0 - MOVE.GROUND_ACCELERATION * 0.1), "a perpendicular key does not brake: x=%f" % side.x)
	# Same direction: no braking either.
	var same := MOVE.step_horizontal(Vector2(3.0, 0.0), Vector2(1.0, 0.0), 6.0, true, false, false, 0.1)
	_check(is_equal_approx(same.x, 3.0 + MOVE.GROUND_ACCELERATION * 0.1), "the same direction just accelerates: x=%f" % same.x)
	# After the stop the player accelerates back the other way (no sticking at zero).
	var velocity := run
	for frame in range(30):
		velocity = MOVE.step_horizontal(velocity, Vector2(-1.0, 0.0), 6.0, true, false, false, DT)
	_check(velocity.x < -1.0, "holding the opposite key keeps going the other way after the stop: x=%f" % velocity.x)
	# The accuracy of the stop: standing-still multiplier right at the end of the counter-strafe.
	var stopped := run
	for frame in range(6):
		stopped = MOVE.step_horizontal(stopped, Vector2(-1.0, 0.0), 6.0, true, false, false, DT)
	_check(FEEL.movement_multiplier(stopped.length(), true, false, false) <= 1.05, "after a 0.1 s counter-strafe the shot is almost fully accurate (speed %.2f)" % stopped.length())


func _test_counter_strafe_is_ground_only() -> void:
	var run := Vector2(6.0, 0.0)
	var opposite := Vector2(-1.0, 0.0)
	var air := MOVE.step_horizontal(run, opposite, 6.0, false, false, false, 0.1)
	_check(is_equal_approx(air.x, 6.0 - MOVE.AIR_ACCELERATION * 0.1), "no braking boost in the air: x=%f" % air.x)
	var ice := MOVE.step_horizontal(run, opposite, 6.0, true, false, true, 0.1)
	_check(is_equal_approx(ice.x, 6.0 - MOVE.GROUND_ACCELERATION * 0.1), "ice keeps its own slippery rule: x=%f" % ice.x)
	var slide := MOVE.step_horizontal(run, opposite, 6.0, true, true, false, 0.1)
	_check(is_equal_approx(slide.x, 6.0 - MOVE.SLIDE_ACCELERATION * 0.1), "a slide cannot be braked instantly: x=%f" % slide.x)


func _test_accuracy_curve() -> void:
	_check(is_equal_approx(FEEL.movement_multiplier(0.0, true, false, false), 1.0), "standing is 1.0")
	_check(is_equal_approx(FEEL.movement_multiplier(1.2, true, false, false), 1.0), "the settled band (<= 1.2 m/s) is still 1.0")
	_check(is_equal_approx(FEEL.movement_multiplier(6.0, true, false, false), 1.35), "walking speed is 1.35")
	_check(is_equal_approx(FEEL.movement_multiplier(9.0, true, false, false), 1.9), "sprint speed is 1.9")
	_check(is_equal_approx(FEEL.movement_multiplier(12.0, true, false, false), 2.0), "capped at 2.0 on the ground")
	_check(is_equal_approx(FEEL.movement_multiplier(0.0, false, false, false), 2.4), "airborne is 2.4")
	_check(is_equal_approx(FEEL.movement_multiplier(6.0, true, true, false), 1.3), "sliding is 1.3")
	_check(is_equal_approx(FEEL.movement_multiplier(0.0, true, false, true), 0.55), "aiming while still is 0.55")
	# Continuous and non-decreasing in the speed: no jump the player can exploit by sitting at a threshold.
	var previous := FEEL.movement_multiplier(0.0, true, false, false)
	var worst_step := 0.0
	var speed := 0.01
	while speed <= 14.0:
		var value := FEEL.movement_multiplier(speed, true, false, false)
		worst_step = maxf(worst_step, absf(value - previous))
		_check(value >= previous - 0.000001, "accuracy never improves with speed (at %.2f m/s)" % speed)
		previous = value
		speed += 0.01
	_check(worst_step < 0.01, "no jumps in the curve, largest 0.01 m/s step changed it by %f" % worst_step)


func _test_recoil_pattern() -> void:
	var weapon := {"kick_pitch_deg": 1.0, "kick_yaw_deg": 1.0, "bloom_per_shot_deg": 0.0}
	var unit := deg_to_rad(1.0)
	var a = FEEL.Tracker.new()
	var b = FEEL.Tracker.new()
	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	rng_a.seed = 1
	rng_b.seed = 999
	var yaws: Array[float] = []
	for shot in range(8):
		var ka: Dictionary = a.fire(weapon, false, 1.0, rng_a)
		var kb: Dictionary = b.fire(weapon, false, 1.0, rng_b)
		_check(is_equal_approx(float(ka.pitch), float(kb.pitch)), "the vertical kick does not depend on the dice (shot %d)" % shot)
		_check(is_equal_approx(float(ka.pitch), unit * float(FEEL.PATTERN_PITCH[shot])), "shot %d pitch follows the table" % shot)
		var expected_yaw: float = unit * sin(float(shot) * 0.8) * clampf(float(shot) / 3.0, 0.0, 1.0)
		var tolerance: float = unit * 0.15 + 0.00001
		_check(absf(float(ka.yaw) - expected_yaw) <= tolerance and absf(float(kb.yaw) - expected_yaw) <= tolerance, "shot %d sideways kick follows the sweep within the small jitter" % shot)
		yaws.append(float(ka.yaw))
	_check(is_zero_approx(yaws[0]), "the first shot has no sideways kick, got %f" % yaws[0])
	var has_left := false
	var has_right := false
	for yaw in yaws:
		has_left = has_left or yaw < -unit * 0.2
		has_right = has_right or yaw > unit * 0.2
	_check(has_left and has_right, "the sweep goes one way and then back")
	# A pause inside a burst keeps the pattern, a longer pause restarts it.
	var tracker = FEEL.Tracker.new()
	for shot in range(5):
		tracker.fire(weapon, false)
	tracker.step(0.2)
	_check(tracker.shot_index == 5, "a 0.2 s pause is still the same burst")
	tracker.step(0.2)
	_check(tracker.shot_index == 0, "a 0.4 s pause starts the pattern over")
	var restart: Dictionary = tracker.fire(weapon, false)
	_check(is_equal_approx(float(restart.pitch), unit) and is_zero_approx(float(restart.yaw)), "the next burst starts with the accurate first kick")
	tracker.reset()
	_check(tracker.shot_index == 0, "reset clears the burst counter")


