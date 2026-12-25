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

	# The eye height is a critically damped spring: starts at rest, no overshoot, no top-speed kick on the first frame.
	var spring := CameraFeel.new()
	var heights_down: Array[float] = []
	for _i in range(90):
		spring.step(1.0 / 60.0, 0.0, 0.0, false, true, true, 0.0)
		heights_down.append(spring.eye_height())
	var spring_monotonic := true
	var spring_rate := 0.0
	for i in range(1, heights_down.size()):
		if heights_down[i] > heights_down[i - 1] + 0.00001:
			spring_monotonic = false
		spring_rate = maxf(spring_rate, absf(heights_down[i] - heights_down[i - 1]) * 60.0)
	# An exponential ease at the old rate (12/s) moved 0.0906 m in the first frame of this 0.5 m drop; the spring starts at rest.
	_check(absf(CameraFeel.STAND_HEIGHT - heights_down[0]) < 0.03, "the eye starts the slide drop at rest, a third of the old first step (%.4f m, was 0.0906)" % (CameraFeel.STAND_HEIGHT - heights_down[0]))
	_check(spring_monotonic and heights_down.min() >= CameraFeel.SLIDE_HEIGHT - 0.0005, "the slide drop is monotonic and never undershoots the slide height (%.4f)" % heights_down.min())
	_check(spring_rate < 4.2, "the slide drop peaks below 4.2 m/s (%.2f)" % spring_rate)
	var spring_up := CameraFeel.new()
	for _i in range(90):
		spring_up.step(1.0 / 60.0, 0.0, 0.0, false, true, true, 0.0)
	var rise_overshoot := 0.0
	for _i in range(90):
		spring_up.step(1.0 / 60.0, 0.0, 0.0, false, false, true, 0.0)
		rise_overshoot = maxf(rise_overshoot, spring_up.eye_height() - CameraFeel.STAND_HEIGHT)
	_check(rise_overshoot < 0.0005, "coming out of the slide never overshoots the stand height (%.4f m)" % rise_overshoot)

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

	_jump_deaths_and_respawns()
	await _check_player()

	if failures.is_empty():
		print("PASS: %d camera feel checks" % checks)
		quit(0)
	else:
		quit(1)


## The transitions the player feels most: a sprinting jump, a long fall, dying (also while aiming) and respawning.
func _jump_deaths_and_respawns() -> void:
	var sprint_fov := CameraFeel.HIP_FOV + CameraFeel.SPRINT_KICK
	# A sprinting jump: the kick stays while airborne, so the hop does not pump the view.
	var hop := CameraFeel.new()
	_simulate(hop, 3.0, 60.0, 0.0, 9.0, true, false, true, 0.0)
	var hop_trace: Array = []
	_simulate(hop, 0.8, 60.0, 0.0, 9.0, true, false, false, 4.0, hop_trace)
	_simulate(hop, 0.5, 60.0, 0.0, 9.0, true, false, true, -3.0, hop_trace)
	var lowest := 99.0
	var step := 0.0
	for i in hop_trace.size():
		lowest = minf(lowest, hop_trace[i])
		if i > 0:
			step = maxf(step, absf(hop_trace[i] - hop_trace[i - 1]))
	_check(lowest > sprint_fov - 0.3, "a sprinting jump does not pump the view (lowest %.2f, sprint %.2f)" % [lowest, sprint_fov])
	_check(step < 0.2, "a sprinting jump moves the FOV only slightly per frame (%.3f deg)" % step)
	# Releasing sprint in the air fades the kick (it is not held for ever).
	var released := CameraFeel.new()
	_simulate(released, 3.0, 60.0, 0.0, 9.0, true, false, true, 0.0)
	_simulate(released, 1.5, 60.0, 0.0, 9.0, false, false, false, 0.0)
	_check(released.fov < sprint_fov - 1.5, "letting go of sprint in the air still fades the kick (%.2f)" % released.fov)
	# A long fall does not keep the kick for ever either.
	var fall := CameraFeel.new()
	_simulate(fall, 3.0, 60.0, 0.0, 9.0, true, false, true, 0.0)
	_simulate(fall, 4.0, 60.0, 0.0, 9.0, true, false, false, -20.0)
	_check(fall.fov < CameraFeel.HIP_FOV + 0.3, "a long fall lets the sprint kick fade (%.2f)" % fall.fov)

	# Dying while sprinting: eases out, never snaps, monotonic.
	var dead := CameraFeel.new()
	_simulate(dead, 3.0, 60.0, 0.0, 9.0, true, false, true, 0.0)
	dead.begin_death()
	var death_trace: Array = []
	_simulate(dead, 2.5, 60.0, 0.0, 0.0, false, false, true, 0.0, death_trace)
	var death_step := 0.0
	var death_monotonic := true
	for i in range(1, death_trace.size()):
		death_step = maxf(death_step, absf(death_trace[i] - death_trace[i - 1]))
		if death_trace[i] > death_trace[i - 1] + 0.0001:
			death_monotonic = false
	_check(death_step <= CameraFeel.SETTLE_FOV_SPEED / 60.0 + 0.001, "dying moves the FOV at most %.2f deg per frame (%.3f)" % [CameraFeel.SETTLE_FOV_SPEED / 60.0, death_step])
	_check(death_monotonic and absf(dead.fov - CameraFeel.HIP_FOV) < 0.1, "dying fades the sprint kick out monotonically to the hip FOV (%.2f)" % dead.fov)
	# Dying while aimed in: the zoom opens at the settle speed, not in a blink.
	var dead_aim := CameraFeel.new()
	_simulate(dead_aim, 2.0, 60.0, 1.0, 0.0, false, false, true, 0.0)
	dead_aim.begin_death()
	var aim_trace: Array = []
	_simulate(dead_aim, 1.0, 60.0, 0.0, 0.0, false, false, true, 0.0, aim_trace)
	var aim_step := CameraFeel.ADS_FOV
	var aim_biggest := 0.0
	for value: float in aim_trace:
		aim_biggest = maxf(aim_biggest, absf(value - aim_step))
		aim_step = value
	_check(aim_biggest <= CameraFeel.SETTLE_FOV_SPEED / 60.0 + 0.001, "dying while aimed in opens the view gradually (%.3f deg per frame at most)" % aim_biggest)

	# Respawn: continues from the current view, a bump that starts and ends at rest, the same at every frame rate.
	var ends: Array[float] = []
	var eye_ends: Array[float] = []
	for fps: float in [30.0, 60.0, 144.0]:
		var spawn := CameraFeel.new()
		spawn.begin_respawn()
		var fov_trace: Array = []
		var eye_trace: Array = []
		var dt := 1.0 / fps
		for _i in int(round(1.4 * fps)):
			fov_trace.append(spawn.step(dt, 0.0, 0.0, false, false, true, 0.0))
			eye_trace.append(spawn.eye_height())
		var peak_fov: float = fov_trace.max()
		var low_eye: float = eye_trace.min()
		var fov_step := absf(float(fov_trace[0]) - CameraFeel.HIP_FOV)
		var eye_step := absf(float(eye_trace[0]) - CameraFeel.STAND_HEIGHT)
		for i in range(1, fov_trace.size()):
			fov_step = maxf(fov_step, absf(float(fov_trace[i]) - float(fov_trace[i - 1])))
			eye_step = maxf(eye_step, absf(float(eye_trace[i]) - float(eye_trace[i - 1])))
		ends.append(float(fov_trace[fov_trace.size() - 1]))
		eye_ends.append(float(eye_trace[eye_trace.size() - 1]))
		_check(peak_fov > CameraFeel.HIP_FOV + 1.0 and peak_fov <= CameraFeel.HIP_FOV + CameraFeel.SPAWN_FOV + 0.01, "respawn opens the view by a few degrees (peak %.2f at %d fps)" % [peak_fov, int(fps)])
		_check(low_eye < CameraFeel.STAND_HEIGHT - 0.03 and low_eye >= CameraFeel.STAND_HEIGHT - CameraFeel.SPAWN_DROP - 0.001, "respawn starts the eye a little lower (lowest %.3f at %d fps)" % [low_eye, int(fps)])
		# Rates, not per-frame steps, so the limit is the same at every frame rate (the bump peaks at A * pi / T).
		var fov_rate := fov_step / dt
		var eye_rate := eye_step / dt
		_check(fov_rate < 15.0 and eye_rate < 0.26, "respawn never jumps (largest rate %.1f deg/s, %.3f m/s at %d fps)" % [fov_rate, eye_rate, int(fps)])
	_check(ends.max() - ends.min() < 0.05 and absf(ends[0] - CameraFeel.HIP_FOV) < 0.05, "respawn ends at the hip FOV at 30..144 fps (%.3f..%.3f)" % [ends.min(), ends.max()])
	_check(eye_ends.max() - eye_ends.min() < 0.002 and absf(eye_ends[0] - CameraFeel.STAND_HEIGHT) < 0.002, "and at the stand height (%.4f..%.4f)" % [eye_ends.min(), eye_ends.max()])
	# The spawn bump gives way to aiming, and a pending landing is forgotten.
	var spawn_aim := CameraFeel.new()
	_simulate(spawn_aim, 1.0, 60.0, 1.0, 0.0, false, false, true, 0.0)
	spawn_aim.begin_respawn()
	_simulate(spawn_aim, 0.45, 60.0, 1.0, 0.0, false, false, true, 0.0)
	_check(absf(spawn_aim.fov - CameraFeel.ADS_FOV) < 0.05, "the spawn bump does not widen an aimed view (%.2f)" % spawn_aim.fov)
	var plunge := CameraFeel.new()
	plunge.step(1.0 / 60.0, 0.0, 0.0, false, false, false, -20.0)
	plunge.begin_respawn()
	plunge.step(1.0 / 60.0, 0.0, 0.0, false, false, true, 0.0)
	plunge.step(1.0 / 60.0, 0.0, 0.0, false, false, true, 0.0)
	_check(plunge.dip == 0.0, "respawning at the spawn point is not a landing (no dip)")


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
	var before_death := model.fov
	player.set_combat_dead(true)
	player.call("_process", 1.0 / 60.0)
	_check(absf(camera.fov - before_death) <= CameraFeel.SETTLE_FOV_SPEED / 60.0 + 0.01, "dying does not snap the FOV (%.2f -> %.2f in one frame)" % [before_death, camera.fov])
	var worst_step := 0.0
	var last_fov := camera.fov
	for _i in range(120):
		player.call("_process", 1.0 / 60.0)
		worst_step = maxf(worst_step, absf(camera.fov - last_fov))
		last_fov = camera.fov
	_check(worst_step <= CameraFeel.SETTLE_FOV_SPEED / 60.0 + 0.01, "the FOV fades out smoothly after dying (%.3f deg per frame at most)" % worst_step)
	_check(absf(camera.fov - CameraFeel.HIP_FOV) < 0.1, "and reaches the hip FOV (%.2f)" % camera.fov)
	player.set_combat_dead(false)
	var first := camera.fov
	player.call("_process", 1.0 / 60.0)
	_check(absf(camera.fov - first) < 0.2, "respawning does not snap the FOV (%.3f deg in the first frame)" % absf(camera.fov - first))
	var eye_first := camera.position.y
	player.call("_process", 1.0 / 60.0)
	_check(absf(camera.position.y - eye_first) < 0.01, "respawning does not snap the eye height (%.4f m in a frame)" % absf(camera.position.y - eye_first))
	player.queue_free()
	await process_frame
