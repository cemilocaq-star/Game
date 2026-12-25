extends Node
## Off by default. A 60-second measurement of the running match: average FPS, 1% low, longest frame, draw calls,
## primitives, GPU name, pixel ratio and quality profile. The result is a block of plain text in a selectable text box with a
## COPY button, so a phone owner can send it back (if the clipboard is blocked, long-press the text and select it).
##
## How it starts (nothing else turns it on):
##   * the PERF TEST button in the pause menu (the only way on a phone),
##   * `--perf` or `perf=1` / `?perf=1` in the command line (desktop), `?perf=1` in a web page URL, OXENWAR_PERF=1.
##
## The numbers come from the frames the device really renders, including the HUD. Software-GL runs of this probe say nothing
## about a phone: only the same probe on the phone counts.

const GRAPHICS := preload("res://scripts/graphics_manager.gd")
const UI_PLATFORM := preload("res://scripts/ui/ui_platform.gd")

const DURATION_SECONDS := 60.0
## Frames longer than this are not part of play (scene load, a window being dragged): they are counted, not averaged away.
const HITCH_MS := 100.0

## Seconds to measure; the test shortens it.
var duration := DURATION_SECONDS
var _frame_ms := PackedFloat64Array()
var _draws := 0.0
var _primitives := 0.0
var _info_frames := 0
var _elapsed := 0.0
var _last_usec := 0
var _running := false
var _game: Node
var _layer: CanvasLayer
var _label: Label
var _result_box: PanelContainer
var _text: TextEdit
var _status: Label


## True when the process was started asking for the probe.
static func requested() -> bool:
	if OS.get_environment("OXENWAR_PERF") == "1":
		return true
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		var text := str(arg)
		if text == "--perf" or text == "perf=1" or text == "?perf=1" or text == "--perf=1":
			return true
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var query: Variant = Engine.get_singleton("JavaScriptBridge").eval("window.location.search", true)
		return "perf=1" in str(query)
	return false


## What a list of frame times (milliseconds) says. 1% low is the frame rate of the slowest 1% of frames (at least one).
static func summarize(frame_ms: PackedFloat64Array) -> Dictionary:
	var count := frame_ms.size()
	if count == 0:
		return {"frames": 0, "seconds": 0.0, "avg_fps": 0.0, "low1_fps": 0.0, "longest_ms": 0.0, "hitches": 0, "median_ms": 0.0}
	var total := 0.0
	var longest := 0.0
	var hitches := 0
	for ms in frame_ms:
		total += ms
		longest = maxf(longest, ms)
		if ms > HITCH_MS:
			hitches += 1
	var sorted := frame_ms.duplicate()
	sorted.sort()
	var worst := maxi(1, int(ceil(count * 0.01)))
	var worst_sum := 0.0
	for i in range(count - worst, count):
		worst_sum += sorted[i]
	return {
		"frames": count,
		"seconds": total / 1000.0,
		"avg_fps": 1000.0 * count / maxf(total, 0.001),
		"low1_fps": 1000.0 / maxf(worst_sum / worst, 0.001),
		"longest_ms": longest,
		"hitches": hitches,
		"median_ms": sorted[count / 2],
	}


## The text a phone owner copies. One `key: value` per line, so it can be pasted into a chat or a spreadsheet.
static func format_report(summary: Dictionary, info: Dictionary) -> String:
	var lines := PackedStringArray()
	lines.append("OXENWAR PERF REPORT")
	lines.append("profile: %s" % info.get("profile", "?"))
	lines.append("quality: %s (setting %s)" % [info.get("quality", "?"), info.get("quality_setting", "?")])
	lines.append("seconds: %.1f" % float(summary.get("seconds", 0.0)))
	lines.append("frames: %d" % int(summary.get("frames", 0)))
	lines.append("avg_fps: %.1f" % float(summary.get("avg_fps", 0.0)))
	lines.append("low1_fps: %.1f" % float(summary.get("low1_fps", 0.0)))
	lines.append("median_frame_ms: %.2f" % float(summary.get("median_ms", 0.0)))
	lines.append("longest_frame_ms: %.1f" % float(summary.get("longest_ms", 0.0)))
	lines.append("frames_over_%dms: %d" % [int(HITCH_MS), int(summary.get("hitches", 0))])
	lines.append("draw_calls_avg: %.0f" % float(info.get("draws", 0.0)))
	lines.append("triangles_avg: %.0f" % float(info.get("primitives", 0.0)))
	lines.append("gpu: %s" % info.get("gpu", "?"))
	lines.append("renderer: %s" % info.get("renderer", "?"))
	lines.append("dpr: %.2f" % float(info.get("dpr", 1.0)))
	lines.append("viewport: %s" % info.get("viewport", "?"))
	lines.append("screen: %s" % info.get("screen", "?"))
	lines.append("device: %s / %s" % [info.get("os", "?"), info.get("model", "?")])
	lines.append("build: %s" % info.get("build", "?"))
	return "\n".join(lines)


func start(game: Node) -> void:
	if _running:
		return
	_game = game
	_frame_ms = PackedFloat64Array()
	_draws = 0.0
	_primitives = 0.0
	_info_frames = 0
	_elapsed = 0.0
	_last_usec = 0
	_running = true
	_build_overlay()
	_show_progress(true)


func is_running() -> bool:
	return _running


func _process(_delta: float) -> void:
	if not _running:
		return
	var now := Time.get_ticks_usec()
	if _last_usec != 0:
		var ms := (now - _last_usec) / 1000.0
		_frame_ms.append(ms)
		_elapsed += ms / 1000.0
		_draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		_primitives += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		_info_frames += 1
	_last_usec = now
	if is_instance_valid(_label):
		_label.text = "PERF TEST  %d / %d s   %.0f fps" % [int(_elapsed), int(duration), 1000.0 / maxf(_frame_ms[_frame_ms.size() - 1] if _frame_ms.size() > 0 else 16.0, 0.1)]
	if _elapsed >= duration:
		_finish()


func _finish() -> void:
	_running = false
	var summary := summarize(_frame_ms)
	var info := _device_info()
	info["draws"] = _draws / maxf(_info_frames, 1)
	info["primitives"] = _primitives / maxf(_info_frames, 1)
	var report := format_report(summary, info)
	print(report)
	_show_progress(false)
	_show_result(report)


func _device_info() -> Dictionary:
	var quality := "?"
	var quality_setting := "?"
	var profile := "?"
	if _game != null and _game.get("graphics") != null:
		var graphics = _game.get("graphics")
		quality = str(graphics.resolved_quality)
		quality_setting = str(graphics.quality_setting)
		profile = GRAPHICS.profile_name(quality, UI_PLATFORM.is_touch())
	var window := get_viewport().get_visible_rect().size
	var screen := DisplayServer.screen_get_size()
	return {
		"profile": profile, "quality": quality, "quality_setting": quality_setting,
		"gpu": RenderingServer.get_video_adapter_name(),
		"renderer": "%s / %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_api_version()],
		"dpr": DisplayServer.screen_get_scale(),
		"viewport": "%dx%d" % [int(window.x), int(window.y)],
		"screen": "%dx%d" % [screen.x, screen.y],
		"os": OS.get_name(), "model": OS.get_model_name(),
		"build": str(ProjectSettings.get_setting("application/config/version", "dev")),
	}


func _build_overlay() -> void:
	if is_instance_valid(_layer):
		return
	_layer = CanvasLayer.new()
	_layer.name = "PerfProbeLayer"
	_layer.layer = 120
	add_child(_layer)
	_label = Label.new()
	_label.name = "PerfProgress"
	_label.position = Vector2(12, 4)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_layer.add_child(_label)
	_result_box = PanelContainer.new()
	_result_box.name = "PerfResult"
	_result_box.visible = false
	_result_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_result_box.custom_minimum_size = Vector2(520, 420)
	_layer.add_child(_result_box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_result_box.add_child(column)
	var title := Label.new()
	title.text = "PERF TEST DONE: copy this text and send it"
	column.add_child(title)
	_text = TextEdit.new()
	_text.name = "PerfText"
	_text.editable = false
	_text.context_menu_enabled = true
	_text.selecting_enabled = true
	_text.custom_minimum_size = Vector2(500, 300)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_text)
	_status = Label.new()
	column.add_child(_status)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	var copy := Button.new()
	copy.name = "PerfCopy"
	copy.text = "COPY"
	copy.custom_minimum_size = Vector2(160, 56)
	copy.pressed.connect(_copy)
	buttons.add_child(copy)
	var close := Button.new()
	close.name = "PerfClose"
	close.text = "CLOSE"
	close.custom_minimum_size = Vector2(160, 56)
	close.pressed.connect(_close)
	buttons.add_child(close)


func _show_progress(on: bool) -> void:
	if is_instance_valid(_label):
		_label.visible = on


func _show_result(report: String) -> void:
	_text.text = report
	_text.select_all()
	_status.text = ""
	_result_box.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Fails soft: when the platform refuses the clipboard the text stays selected for a manual copy.
func _copy() -> void:
	var landed := false
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(_text.text)
		landed = DisplayServer.clipboard_get() == _text.text
	_status.text = "Copied." if landed else "Clipboard blocked: long-press the text, select all and copy by hand."
	_text.select_all()
	_text.grab_focus()


func _close() -> void:
	_result_box.visible = false
	if not OS.has_feature("mobile") and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
