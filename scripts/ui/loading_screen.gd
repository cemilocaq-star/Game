extends CanvasLayer
## What the player sees between pressing START in the menu and standing in the room: the map and mode,
## what is being done right now, a progress bar and a small moving mark, so the screen is never blank or
## frozen-looking. main.gd drives it (`step`), and closes it (`finish`) once the world is built and the
## server has put the player in a room, or it has turned out that there is no server.

const THEME := preload("res://scripts/ui/ui_theme.gd")
const SCALED_ROOT := preload("res://scripts/ui/scaled_root.gd")
const GAME_HUD := preload("res://scripts/ui/game_hud.gd")

## After this long the player may stop waiting for a server.
const SKIP_AFTER_SECONDS := 8.0
## And after this long the screen closes by itself (a sleeping free-tier server needs up to 75 s).
const GIVE_UP_SECONDS := 90.0
const FADE_SECONDS := 0.35

## The player pressed "leave" or "continue offline".
signal skipped
signal closed

var _root: Control
var _column: VBoxContainer
var _title: Label
var _subtitle: Label
var _status: Label
var _bar: ProgressBar
var _spinner: Control
var _skip_button: Button
var _age := 0.0
var _target_progress := 0.0
var _finishing := false


class Spinner extends Control:
	var turn := 0.0

	func _process(delta: float) -> void:
		turn = fmod(turn + delta * 4.0, TAU)
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		draw_arc(center, size.x * 0.4, turn, turn + TAU * 0.7, 24, Color("#27D7E7"), 4.0, true)


func _init() -> void:
	name = "MatchLoadingScreen"
	layer = 90
	_root = SCALED_ROOT.new()
	_root.theme = THEME.make_theme()
	add_child(_root)


func _ready() -> void:
	var background := ColorRect.new()
	background.name = "Backdrop"
	background.color = Color("#08131F")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	# The whole screen, under the notch as well; only the text stays inside the safe area.
	_root.add_child(background)
	_root.move_child(background, 0)
	background.mouse_filter = Control.MOUSE_FILTER_STOP

	_column = VBoxContainer.new()
	_column.name = "LoadingColumn"
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_theme_constant_override("separation", 10)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.anchor_left = 0.5
	_column.anchor_right = 0.5
	_column.anchor_top = 0.5
	_column.anchor_bottom = 0.5
	_column.offset_left = -190.0
	_column.offset_right = 190.0
	_column.offset_top = -140.0
	_column.offset_bottom = 140.0
	_root.content.add_child(_column)

	_title = GAME_HUD.label(_column, "OXENWAR", THEME.SIZE_HERO, THEME.INK, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	_subtitle = GAME_HUD.label(_column, "", THEME.SIZE_M, THEME.WARM, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	var spinner := Spinner.new()
	spinner.name = "Spinner"
	spinner.custom_minimum_size = Vector2(44.0, 44.0)
	spinner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	spinner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(spinner)
	_spinner = spinner
	_status = GAME_HUD.label(_column, "Loading...", THEME.SIZE_S, THEME.MUTED, "semibold", HORIZONTAL_ALIGNMENT_CENTER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bar = ProgressBar.new()
	_bar.name = "LoadingBar"
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.custom_minimum_size = Vector2(0.0, 6.0)
	_bar.add_theme_stylebox_override("background", THEME.box_style(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 3, 0))
	_bar.add_theme_stylebox_override("fill", THEME.box_style(THEME.ACCENT, THEME.ACCENT, 3, 0))
	_column.add_child(_bar)
	_skip_button = Button.new()
	_skip_button.name = "SkipWaiting"
	_skip_button.text = "PLAY OFFLINE"
	_skip_button.custom_minimum_size = Vector2(220.0, maxf(48.0, _root.touch_target))
	_skip_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_skip_button.visible = false
	_skip_button.pressed.connect(func():
		skipped.emit()
		finish())
	_column.add_child(_skip_button)


func describe(map_name: String, mode: String) -> void:
	_subtitle.text = "%s  •  %s" % [map_name, mode.replace("_", " ").to_upper()]


## `progress` is 0..1; it never goes backwards.
func step(text: String, progress: float = -1.0) -> void:
	if is_instance_valid(_status) and not text.is_empty():
		_status.text = text
	if progress >= 0.0:
		_target_progress = maxf(_target_progress, clampf(progress, 0.0, 1.0))


func is_finishing() -> bool:
	return _finishing


func finish() -> void:
	if _finishing:
		return
	_finishing = true
	_bar.value = 1.0
	_skip_button.visible = false
	closed.emit()
	# Nothing below may eat input while the screen fades away.
	for node in _root.find_children("*", "Control", true, false):
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, FADE_SECONDS)
	tween.tween_callback(queue_free)


func _process(delta: float) -> void:
	if _finishing:
		return
	_age += delta
	_bar.value = move_toward(_bar.value, _target_progress, delta * 1.6)
	if _age >= SKIP_AFTER_SECONDS:
		_skip_button.visible = true
	if _age >= GIVE_UP_SECONDS:
		skipped.emit()
		finish()
