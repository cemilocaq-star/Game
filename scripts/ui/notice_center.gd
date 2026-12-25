extends VBoxContainer
## Short messages during a match (events, round changes, warnings), one place for all of them: under the
## clock and above the middle of the view. At most MAX_VISIBLE are on screen. A message of higher priority
## pushes a lower one out, a lower one waits for a free line, and whatever waited too long is dropped, so
## the screen never fills up and old news never shows up late. The same text is never shown twice at once.

const THEME := preload("res://scripts/ui/ui_theme.gd")

enum { INFO, IMPORTANT, CRITICAL }

const MAX_VISIBLE := 2
const MAX_WAITING := 4
## Seconds on screen, by priority.
const SHOW_SECONDS: Array[float] = [1.8, 2.6, 3.4]
## Seconds a message may wait for a free line before it is stale, by priority.
const WAIT_SECONDS: Array[float] = [3.0, 7.0, 10.0]
const FADE_IN := 0.12
const FADE_OUT := 0.4
## Text sizes by priority; a phone uses the compact set so two lines stay above the crosshair.
const SIZES: Array[int] = [16, 18, 21]
const COMPACT_SIZES: Array[int] = [14, 16, 18]
const MIN_FONT := 11
const COLORS: Array[Color] = [Color("#E8F4FF"), Color(1.0, 0.82, 0.25), Color("#FF8A5C")]

var compact := false
## Holds every message back (and hides the lines) while something bigger owns the screen: the countdown,
## a results screen, the loading screen.
var held := false:
	set(value):
		held = value
		visible = not value

## [{"text", "priority", "left", "label"}], oldest first.
var _shown: Array[Dictionary] = []
## [{"text", "priority", "left"}], oldest first.
var _waiting: Array[Dictionary] = []


func _init() -> void:
	name = "NoticeCenter"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 2)
	alignment = BoxContainer.ALIGNMENT_BEGIN


func push(text: String, priority: int = INFO) -> void:
	if text.is_empty():
		return
	priority = clampi(priority, INFO, CRITICAL)
	for entry in _shown:
		if str(entry.text) == text:
			entry.left = maxf(float(entry.left), SHOW_SECONDS[priority])
			return
	for entry in _waiting:
		if str(entry.text) == text:
			return
	if not held and (_shown.size() < MAX_VISIBLE or _make_room(priority)):
		_show(text, priority)
		return
	_waiting.append({"text": text, "priority": priority, "left": WAIT_SECONDS[priority]})
	while _waiting.size() > MAX_WAITING:
		_waiting.remove_at(_least_important(_waiting))


## Removes every message (leaving a match, a new round screen).
func clear() -> void:
	for entry in _shown:
		_drop_label(entry)
	_shown.clear()
	_waiting.clear()


## The texts on screen now, oldest first (tests).
func shown_texts() -> Array[String]:
	var texts: Array[String] = []
	for entry in _shown:
		texts.append(str(entry.text))
	return texts


func waiting_count() -> int:
	return _waiting.size()


func _process(delta: float) -> void:
	tick(delta)


## One step of the clocks; public so tests can run time by hand.
func tick(delta: float) -> void:
	for index in range(_waiting.size() - 1, -1, -1):
		_waiting[index].left = float(_waiting[index].left) - delta
		if float(_waiting[index].left) <= 0.0:
			_waiting.remove_at(index)
	if held:
		return
	for index in range(_shown.size() - 1, -1, -1):
		var entry := _shown[index]
		entry.left = float(entry.left) - delta
		var label: Label = entry.label
		if float(entry.left) <= 0.0:
			_drop_label(entry)
			_shown.remove_at(index)
			continue
		entry.age = float(entry.age) + delta
		label.modulate.a = minf(clampf(float(entry.age) / FADE_IN, 0.0, 1.0), clampf(float(entry.left) / FADE_OUT, 0.0, 1.0))
	while _shown.size() < MAX_VISIBLE and not _waiting.is_empty():
		var next := _most_important(_waiting)
		var entry := _waiting[next]
		_waiting.remove_at(next)
		_show(str(entry.text), int(entry.priority))


## Frees a line for a message of `priority` by removing the oldest of the least important ones below it.
## Critical messages always get a line.
func _make_room(priority: int) -> bool:
	if _shown.is_empty():
		return true
	var victim := _least_important(_shown)
	if int(_shown[victim].priority) >= priority and priority < CRITICAL:
		return false
	_drop_label(_shown[victim])
	_shown.remove_at(victim)
	return true


static func _least_important(entries: Array[Dictionary]) -> int:
	var found := 0
	for index in range(1, entries.size()):
		if int(entries[index].priority) < int(entries[found].priority):
			found = index
	return found


static func _most_important(entries: Array[Dictionary]) -> int:
	var found := 0
	for index in range(1, entries.size()):
		if int(entries[index].priority) > int(entries[found].priority):
			found = index
	return found


func _show(text: String, priority: int) -> void:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.modulate.a = 0.0
	label.add_theme_font_override("font", THEME.font("bold"))
	# One line each: a long message gets a smaller type instead of a second line, so two notices never
	# grow into the middle of the view.
	var font_size: int = (COMPACT_SIZES if compact else SIZES)[priority]
	var font := THEME.font("bold")
	var room := maxf(size.x, 120.0)
	while font_size > MIN_FONT and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		font_size -= 1
	label.add_theme_font_size_override("font_size", font_size)
	label.clip_text = true
	label.add_theme_color_override("font_color", COLORS[priority])
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	_shown.append({"text": text, "priority": priority, "left": SHOW_SECONDS[priority], "age": 0.0, "label": label})


func _drop_label(entry: Dictionary) -> void:
	var label: Label = entry.get("label")
	if is_instance_valid(label):
		remove_child(label)
		label.queue_free()
