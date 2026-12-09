extends SceneTree
## Camera / FOV feel (scripts/camera_feel.gd): smooth, limited, one owner, the same at any frame rate.
## Pure model checks plus a check on the real local player (respawn reset, slide height without a jump).

const PLAYER := preload("res://scripts/player.gd")

var failures: Array[String] = []
var checks := 0


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


## Runs `seconds` of one situation at `fps` and returns the model; `trace` collects the FOV after each frame.
func _simulate(feel: CameraFeel, seconds: float, fps: float, aim: float, speed: float, sprinting: bool, sliding: bool, grounded: bool, vertical: float, trace: Array = []) -> void:
	var dt := 1.0 / fps
	var frames := int(round(seconds * fps))
	for _i in range(frames):
		trace.append(feel.step(dt, aim, speed, sprinting, sliding, grounded, vertical))


func _run() -> void:
	# --- resting and steady states ---------------------------------------------------------------------
	var feel := CameraFeel.new()
	_simulate(feel, 1.0, 60.0, 0.0, 0.0, false, false, true, 0.0)
	_check(is_equal_approx(feel.fov, CameraFeel.HIP_FOV), "standing still keeps the hip FOV (%.2f)" % feel.fov)
	_check(is_equal_approx(feel.eye_height(), CameraFeel.STAND_HEIGHT), "standing keeps the stand height")

	_simulate(feel, 3.0, 60.0, 0.0, 9.0, true, false, true, 0.0)
	_check(absf(feel.fov - (CameraFeel.HIP_FOV + CameraFeel.SPRINT_KICK)) < 0.05, "a steady sprint settles at hip + kick (%.2f)" % feel.fov)
	_check(feel.fov <= CameraFeel.MAX_FOV and feel.fov >= CameraFeel.MIN_FOV, "sprint FOV is inside the limits")

	var walking := CameraFeel.new()
	_simulate(walking, 2.0, 60.0, 0.0, 6.0, true, false, true, 0.0)
	_check(absf(walking.fov - CameraFeel.HIP_FOV) < 0.05, "walking speed with the sprint key does not widen the view (%.2f)" % walking.fov)

	# --- sprint stop settles back, no overshoot, no flicker --------------------------------------------
	var trace: Array = []
	_simulate(feel, 2.5, 60.0, 0.0, 0.0, false, false, true, 0.0, trace)
	_check(absf(feel.fov - CameraFeel.HIP_FOV) < 0.1, "stopping returns to the hip FOV (%.2f)" % feel.fov)
	var monotonic := true
	for i in range(1, trace.size()):
		if trace[i] > trace[i - 1] + 0.0001 or trace[i] < CameraFeel.HIP_FOV - 0.0001:
			monotonic = false
	_check(monotonic, "the way back is monotonic and never undershoots the hip FOV")

	# --- aiming wins over the kicks and effects do not stack -------------------------------------------
	var aimed := CameraFeel.new()
	_simulate(aimed, 3.0, 60.0, 1.0, 9.0, true, false, true, 0.0)
	_check(absf(aimed.fov - CameraFeel.ADS_FOV) < 0.05, "aiming at full blend gives the ADS FOV even while sprinting (%.2f)" % aimed.fov)
	var half := CameraFeel.new()
	_simulate(half, 3.0, 60.0, 0.5, 9.0, true, false, true, 0.0)
	_check(half.fov < CameraFeel.HIP_FOV and half.fov > CameraFeel.ADS_FOV, "half aimed is between hip and ADS (%.2f)" % half.fov)
	var slide_sprint := CameraFeel.new()
	_simulate(slide_sprint, 3.0, 60.0, 0.0, 11.0, true, true, true, 0.0)
	_check(absf(slide_sprint.fov - (CameraFeel.HIP_FOV + CameraFeel.SLIDE_KICK)) < 0.05, "a slide replaces the sprint kick instead of adding to it (%.2f)" % slide_sprint.fov)
	var worst := CameraFeel.new()
	_simulate(worst, 2.0, 60.0, 0.0, 30.0, true, true, true, 0.0)
	_check(worst.fov <= CameraFeel.MAX_FOV, "absurd inputs stay under the maximum FOV")

	# --- no sudden jumps ---------------------------------------------------------------------------------
	var jump_trace: Array = []
	var abrupt := CameraFeel.new()
	_simulate(abrupt, 0.5, 60.0, 0.0, 9.0, true, false, true, 0.0, jump_trace)
	_simulate(abrupt, 0.2, 60.0, 1.0, 0.0, false, false, true, 0.0, jump_trace)
	_simulate(abrupt, 0.5, 60.0, 0.0, 9.0, true, false, true, 0.0, jump_trace)
	var biggest := 0.0
	for i in range(1, jump_trace.size()):
		biggest = maxf(biggest, absf(jump_trace[i] - jump_trace[i - 1]))
	_check(biggest <= CameraFeel.MAX_FOV_SPEED / 60.0 + 0.001, "no frame changes the FOV by more than the speed limit (%.3f deg)" % biggest)
	var forced := CameraFeel.new()
	var one_frame := forced.step(1.0 / 60.0, 1.0, 0.0, false, false, true, 0.0)
	_check(HIP_FOV_DROP_OK(one_frame), "even a full aim input moves the FOV only a little per frame (%.2f)" % one_frame)

	# --- the same at every frame rate -------------------------------------------------------------------
	var at_fov: Array[float] = []
	for fps in [30.0, 60.0, 90.0, 144.0, 240.0]:
		var model := CameraFeel.new()
		_simulate(model, 0.4, fps, 0.0, 9.0, true, false, true, 0.0)
		at_fov.append(model.fov)
	var spread: float = at_fov.max() - at_fov.min()
	_check(spread < 0.2, "the FOV after 0.4 s of sprinting is the same at 30..240 fps (spread %.3f deg)" % spread)
	var heights: Array[float] = []
	for fps in [30.0, 60.0, 144.0]:
		var model := CameraFeel.new()
		_simulate(model, 0.2, fps, 0.0, 0.0, false, true, true, 0.0)
		heights.append(model.eye_height())
	_check(heights.max() - heights.min() < 0.01, "the slide height after 0.2 s is the same at 30..144 fps (spread %.4f m)" % (heights.max() - heights.min()))
	var long_frame := CameraFeel.new()
	long_frame.step(5.0, 0.0, 9.0, true, false, true, 0.0)
	_check(long_frame.fov <= CameraFeel.MAX_FOV and long_frame.fov >= CameraFeel.HIP_FOV, "a 5 s hitch is clamped and cannot throw the FOV")

	# --- slide height and landing -----------------------------------------------------------------------
	var slide := CameraFeel.new()
	var last_height := slide.eye_height()
	var biggest_step := 0.0
	for _i in range(60):
		slide.step(1.0 / 60.0, 0.0, 11.0, false, true, true, 0.0)
		biggest_step = maxf(biggest_step, absf(slide.eye_height() - last_height))
		last_height = slide.eye_height()
	_check(biggest_step < 0.12, "going into a slide lowers the eye gradually (%.3f m per frame at most)" % biggest_step)
	_check(absf(slide.eye_height() - CameraFeel.SLIDE_HEIGHT) < 0.01, "the eye reaches the slide height")

	var soft := CameraFeel.new()
	soft.step(1.0 / 60.0, 0.0, 0.0, false, false, false, -3.0)
	soft.step(1.0 / 60.0, 0.0, 0.0, false, false, true, 0.0)
	soft.step(1.0 / 60.0, 0.0, 0.0, false, false, true, 0.0)
	_check(soft.dip == 0.0, "a soft landing does not dip the eye")

	var hard := CameraFeel.new()
	hard.step(1.0 / 60.0, 0.0, 0.0, false, false, false, -14.0)
	var peak := 0.0
	var dips: Array[float] = []
	for _i in range(60):
		hard.step(1.0 / 60.0, 0.0, 0.0, false, false, true, 0.0)
		dips.append(hard.dip)
		peak = maxf(peak, hard.dip)
	_check(peak > 0.02, "a hard landing dips the eye (%.3f m)" % peak)
	_check(peak <= CameraFeel.LAND_DIP_MAX + 0.0001, "the dip stays under the limit (%.3f m)" % peak)
	var jump_step := 0.0
	for i in range(1, dips.size()):
		jump_step = maxf(jump_step, absf(dips[i] - dips[i - 1]))
	_check(jump_step < 0.04, "the dip builds up over a few frames, not in one (%.3f m per frame at most)" % jump_step)
	_check(dips[dips.size() - 1] < 0.004, "the eye is back after one second (%.4f m)" % dips[dips.size() - 1])

	# --- reset ------------------------------------------------------------------------------------------
	var respawn := CameraFeel.new()
	_simulate(respawn, 1.0, 60.0, 0.6, 9.0, true, false, true, 0.0)
	respawn.step(1.0 / 60.0, 0.0, 0.0, false, true, false, -14.0)
	respawn.reset()
	_check(is_equal_approx(respawn.fov, CameraFeel.HIP_FOV) and is_equal_approx(respawn.eye_height(), CameraFeel.STAND_HEIGHT) and respawn.dip == 0.0, "reset returns to the resting view")
	var after := respawn.step(1.0 / 60.0, 0.0, 0.0, false, false, true, 0.0)
	_check(is_equal_approx(after, CameraFeel.HIP_FOV), "the first frame after a reset has no leftover kick")

	await _check_player()

	if failures.is_empty():
		print("PASS: %d camera feel checks" % checks)
		quit(0)
	else:
		quit(1)


func HIP_FOV_DROP_OK(value: float) -> bool:
	return CameraFeel.HIP_FOV - value <= CameraFeel.MAX_FOV_SPEED / 60.0 + 0.001


## The real local player: it owns one camera feel; dying and respawning resets it; a slide does not jump the eye.
func _check_player() -> void:
	var player = PLAYER.new()
	root.add_child(player)
	await process_frame
	await process_frame
	player.set("_intro_left", 0.0)
	await process_frame
	await process_frame
	var camera: Camera3D = player.get("_camera")
	var model: CameraFeel = player.get("_camera_feel")
	_check(camera != null and model != null, "the player has a camera and a camera feel")
	if camera == null or model == null:
		player.queue_free()
		return
	_check(is_equal_approx(camera.fov, CameraFeel.HIP_FOV), "the player camera starts at the hip FOV (%.2f)" % camera.fov)

	player.apply_server_slide(true)
	player.call("_process", 1.0 / 60.0)
	_check(camera.position.y > CameraFeel.STAND_HEIGHT - 0.12, "a server slide does not teleport the camera down (y %.3f)" % camera.position.y)
	for _i in range(40):
		player.call("_process", 1.0 / 60.0)
	_check(absf(camera.position.y - CameraFeel.SLIDE_HEIGHT) < 0.02, "the camera settles at the slide height (y %.3f)" % camera.position.y)

	player.apply_server_slide(false)
	for _i in range(60):
		player.call("_process", 1.0 / 60.0)
	_check(absf(camera.position.y - CameraFeel.STAND_HEIGHT) < 0.02, "and back to the stand height (y %.3f)" % camera.position.y)

	model.step(1.0 / 60.0, 0.0, 9.0, true, false, true, 0.0)
	for _i in range(30):
		model.step(1.0 / 60.0, 0.0, 9.0, true, false, true, 0.0)
	_check(model.fov > CameraFeel.HIP_FOV + 1.0, "the model carries a sprint kick before the respawn")
	player.set_combat_dead(true)
	_check(is_equal_approx(model.fov, CameraFeel.HIP_FOV), "dying resets the FOV")
	player.set_combat_dead(false)
	player.call("_process", 1.0 / 60.0)
	_check(absf(camera.fov - CameraFeel.HIP_FOV) < 0.01, "respawning starts from the hip FOV (%.2f)" % camera.fov)
	player.queue_free()
	await process_frame
