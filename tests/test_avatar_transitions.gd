extends SceneTree
## Body transitions of a soldier: the lean eases in and out, a landing dips the body over a few frames (and not
## for a small hop), an emote starts upright, everything is the same at any frame rate and no frame jumps.

const AVATAR := preload("res://scripts/skeletal_avatar.gd")

var failures: Array[String] = []
var checks := 0


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _new_avatar():
	var avatar := AVATAR.new()
	root.add_child(avatar)
	avatar.build("outfit_default", Color.RED)
	return avatar


## One frame of the pose. Speeds are along -Z (forward).
func _frame(avatar, dt: float, speed: float, grounded: bool, emote: String = "") -> void:
	avatar.update_pose(dt, speed, Vector3(0.0, 0.0, -speed), grounded, false, emote, true, false)


func _run() -> void:
	# --- pure rule ---------------------------------------------------------------------------------------
	_check(AVATAR.landing_dip(0.1) == 0.0, "a hop of 0.1 s does not dip")
	_check(AVATAR.landing_dip(0.5) > 0.03 and AVATAR.landing_dip(0.5) < AVATAR.LAND_DIP_MAX, "a medium jump dips a little (%.3f)" % AVATAR.landing_dip(0.5))
	_check(is_equal_approx(AVATAR.landing_dip(5.0), AVATAR.LAND_DIP_MAX), "a long fall is capped at LAND_DIP_MAX")

	# --- lean: standing -> running -> stopped, no jumps ---------------------------------------------------
	var avatar = _new_avatar()
	await process_frame
	var spin: Node3D = avatar.get("_spin_root")
	var last_x := spin.rotation.x
	var biggest := 0.0
	for i in range(60):
		_frame(avatar, 1.0 / 60.0, 0.0, true)
	for i in range(90):
		_frame(avatar, 1.0 / 60.0, 7.0, true)
		biggest = maxf(biggest, absf(spin.rotation.x - last_x))
		last_x = spin.rotation.x
	_check(spin.rotation.x < -0.05, "running leans the body forward (%.3f rad)" % spin.rotation.x)
	for i in range(90):
		_frame(avatar, 1.0 / 60.0, 0.0, true)
		biggest = maxf(biggest, absf(spin.rotation.x - last_x))
		last_x = spin.rotation.x
	_check(biggest < 0.03, "the lean changes smoothly (largest step %.4f rad per frame)" % biggest)
	_check(absf(spin.rotation.x) < 0.01, "and comes back upright when the soldier stops (%.4f)" % spin.rotation.x)

	# --- standing: a slow weight shift, small and bounded ------------------------------------------------------
	var sway_max := 0.0
	for i in range(300):
		_frame(avatar, 1.0 / 60.0, 0.0, true)
		sway_max = maxf(sway_max, absf(spin.rotation.z))
	_check(sway_max > 0.004 and sway_max <= AVATAR.IDLE_SWAY + 0.0001, "standing sways a little (%.4f rad, limit %.3f)" % [sway_max, AVATAR.IDLE_SWAY])

	# --- landing after a jump -------------------------------------------------------------------------------
	for i in range(36):
		_frame(avatar, 1.0 / 60.0, 3.0, false)
	var dips: Array[float] = [-spin.position.y]
	for i in range(60):
		_frame(avatar, 1.0 / 60.0, 3.0, true)
		dips.append(-spin.position.y)
	var peak: float = dips.max()
	var step := 0.0
	for i in range(1, dips.size()):
		step = maxf(step, absf(dips[i] - dips[i - 1]))
	_check(peak > 0.03 and peak <= AVATAR.LAND_DIP_MAX + 0.0001, "a landing dips the body (%.3f m)" % peak)
	_check(step < 0.04, "the dip builds over several frames (largest step %.3f m)" % step)
	_check(dips[dips.size() - 1] < 0.003, "and the body is back after a second (%.4f m)" % dips[dips.size() - 1])

	for i in range(6):
		_frame(avatar, 1.0 / 60.0, 3.0, false)
	var hop_peak := 0.0
	for i in range(30):
		_frame(avatar, 1.0 / 60.0, 3.0, true)
		hop_peak = maxf(hop_peak, -spin.position.y)
	_check(hop_peak < 0.001, "a hop of 0.1 s does not move the body (%.4f m)" % hop_peak)

	# --- frame-rate independence ----------------------------------------------------------------------------
	var at: Array[float] = []
	for fps in [30.0, 60.0, 144.0]:
		var other = _new_avatar()
		await process_frame
		var other_spin: Node3D = other.get("_spin_root")
		var dt: float = 1.0 / fps
		for i in range(int(0.6 * fps)):
			_frame(other, dt, 3.0, false)
		for i in range(int(0.15 * fps)):
			_frame(other, dt, 3.0, true)
		at.append(-other_spin.position.y)
		other.queue_free()
	var spread: float = at.max() - at.min()
	_check(spread < 0.015, "the dip 0.15 s after landing is the same at 30/60/144 fps (spread %.4f m)" % spread)

	# --- an emote starts upright -------------------------------------------------------------------------------
	for i in range(30):
		_frame(avatar, 1.0 / 60.0, 3.0, false)
	_frame(avatar, 1.0 / 60.0, 3.0, true)
	_frame(avatar, 1.0 / 60.0, 3.0, true)
	_frame(avatar, 1.0 / 60.0, 0.0, true, "wave")
	_check(is_zero_approx(spin.rotation.x), "an emote right after a landing starts upright (%.4f)" % spin.rotation.x)
	_frame(avatar, 1.0 / 60.0, 0.0, true, "")
	_check(absf(spin.position.y) < 0.01, "and leaves no dip behind after it")

	avatar.queue_free()
	await process_frame
	if failures.is_empty():
		print("PASS: %d avatar transition checks" % checks)
		quit(0)
	else:
		quit(1)
