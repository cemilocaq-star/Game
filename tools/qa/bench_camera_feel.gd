extends SceneTree
## Cost of the camera feel per frame (CPU only, headless): the model is a handful of float operations.
func _initialize() -> void:
	var feel := CameraFeel.new()
	var n := 200000
	var t0 := Time.get_ticks_usec()
	for i in range(n):
		feel.step(1.0 / 60.0, 0.0 if i % 120 < 60 else 1.0, 9.0, i % 200 < 100, false, true, 0.0)
	var us := float(Time.get_ticks_usec() - t0) / float(n)
	print("BENCH CameraFeel.step: %.3f microseconds per call (%d calls) = %.4f %% of a 16.7 ms frame" % [us, n, us / 16666.0 * 100.0])
	quit(0)
