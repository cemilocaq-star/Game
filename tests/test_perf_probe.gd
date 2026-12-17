extends SceneTree
## ?perf=1 measurement: off by default, the summary maths is right, the report carries every field a device check needs,
## and a short run ends with a selectable text box and a COPY button.

const PROBE := preload("res://scripts/perf_probe.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	_check(not PROBE.requested(), "the probe is off unless asked for")
	# 100 frames: 98 at 10 ms, one at 20 ms, one at 50 ms.
	var frames := PackedFloat64Array()
	for i in range(98):
		frames.append(10.0)
	frames.append(20.0)
	frames.append(50.0)
	var s: Dictionary = PROBE.summarize(frames)
	_check(int(s.frames) == 100, "frame count")
	_check(is_equal_approx(float(s.seconds), 1.05), "seconds = sum of frame times (%.3f)" % float(s.seconds))
	_check(absf(float(s.avg_fps) - 100.0 / 1.05) < 0.01, "average fps (%.2f)" % float(s.avg_fps))
	_check(is_equal_approx(float(s.longest_ms), 50.0), "longest frame")
	_check(absf(float(s.low1_fps) - 20.0) < 0.01, "1%% low = fps of the single worst frame of 100 (%.2f)" % float(s.low1_fps))
	_check(int(s.hitches) == 0, "no frame over the hitch limit here")
	var big := PackedFloat64Array([10.0, 250.0])
	_check(int(PROBE.summarize(big).hitches) == 1, "a 250 ms frame counts as a hitch")
	_check(int(PROBE.summarize(PackedFloat64Array()).frames) == 0, "empty input does not crash")
	var report: String = PROBE.format_report(s, {"profile": "Mobile-Low", "gpu": "Test GPU", "draws": 300.4, "primitives": 120000.0, "dpr": 2.5})
	for key in ["avg_fps:", "low1_fps:", "longest_frame_ms:", "draw_calls_avg:", "triangles_avg:", "gpu: Test GPU", "dpr: 2.50", "profile: Mobile-Low"]:
		_check(key in report, "report contains " + key)

	# A short real run.
	var holder := Node.new()
	root.add_child(holder)
	var probe = PROBE.new()
	probe.duration = 0.4
	root.add_child(probe)
	probe.start(holder)
	_check(probe.is_running(), "probe runs after start")
	var guard := 0
	while probe.is_running() and guard < 600:
		await process_frame
		guard += 1
	_check(not probe.is_running(), "probe stops by itself")
	var box: Control = probe.find_child("PerfResult", true, false)
	var text: TextEdit = probe.find_child("PerfText", true, false)
	_check(box != null and box.visible, "result box is shown")
	_check(text != null and not text.editable and text.selecting_enabled and "avg_fps" in text.text, "result is a selectable, read-only text")
	_check(probe.find_child("PerfCopy", true, false) is Button, "COPY button exists")
	if probe.find_child("PerfCopy", true, false) is Button:
		(probe.find_child("PerfCopy", true, false) as Button).pressed.emit()
		var status := probe.find_child("PerfText", true, false).get_parent().get_child(2) as Label
		_check(status.text != "", "COPY always tells the player what happened (copied or blocked)")
	probe.queue_free()
	holder.queue_free()
	await process_frame
	if failures.is_empty():
		print("Perf probe tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
