extends RefCounted
## Warm-up and countdown as the player sees them: the line under the clock, one READY button, the big
## numbers of the shared countdown. The server decides everything (scripts/pre_match.gd); this only shows
## its last message and counts its seconds down locally, so every screen changes at the same moment.

const THEME := preload("res://scripts/ui/ui_theme.gd")
const GAME_HUD := preload("res://scripts/ui/game_hud.gd")

const STAGE_WARMUP := "warmup"
const STAGE_COUNTDOWN := "countdown"
const STAGE_LIVE := "live"
const GO_SECONDS := 0.9

signal ready_pressed(ready: bool)

var root: Control
var ready_button: Button
var count_label: Label
var caption_label: Label
## "" until the server has said anything (or the room has no warm-up).
var stage := ""
var own_ready := false
var _players := 0
var _ready_count := 0
var _loading := 0
var _deadline_ms := 0
var _auto_deadline_ms := -1
var _go_until_ms := 0
var _last_second := 0


## Adds the widgets to the HUD's content control. `touch` sizes the button for a finger; `clearance` is how
## far above the bottom edge the READY button sits (just above the weapon card, clear of the top lines).
func build(parent: Control, touch: bool, target: float, clearance: float = 92.0) -> void:
	root = Control.new()
	root.name = "MatchStart"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(root)

	var height := maxf(target, 48.0) if touch else 40.0
	ready_button = GAME_HUD.button(root, "ReadyButton", "", "READY", "" if touch else "ENTER", THEME.OK, Vector2(180.0, height))
	GAME_HUD.place(ready_button, 0.5, 1.0, -90.0, -(clearance + height), 180.0, height)
	ready_button.focus_mode = Control.FOCUS_NONE
	# A thumb on the movement stick must not stop the other thumb pressing READY.
	ready_button.set("multitouch", touch)
	ready_button.pressed.connect(toggle_ready)
	ready_button.visible = false

	# The count sits above the crosshair, never on it.
	count_label = GAME_HUD.label(root, "", 88, THEME.INK, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	count_label.name = "Countdown"
	GAME_HUD.place(count_label, 0.5, 0.26, -160.0, -8.0, 320.0, 96.0)
	caption_label = GAME_HUD.label(root, "", THEME.SIZE_M, THEME.WARM, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	caption_label.name = "CountdownCaption"
	GAME_HUD.place(caption_label, 0.5, 0.26, -160.0, -30.0, 320.0, 24.0)
	count_label.visible = false
	caption_label.visible = false


func toggle_ready() -> void:
	if stage != STAGE_WARMUP and stage != STAGE_COUNTDOWN:
		return
	ready_pressed.emit(not own_ready)


## True while the server is still in warm-up or counting down.
func active() -> bool:
	return stage == STAGE_WARMUP or stage == STAGE_COUNTDOWN


func counting_down() -> bool:
	return stage == STAGE_COUNTDOWN


## Takes the "prematch" part of a room state ({} when the room has none). `own` is this player's ready
## flag, `loading` how many are still loading, `delay_ms` how old the message is on arrival.
## Returns "countdown_started", "match_start" or "".
func apply(state: Dictionary, own: bool, loading: int, now_ms: int, delay_ms: int = 0) -> String:
	var previous := stage
	stage = str(state.get("stage", ""))
	own_ready = own
	_players = int(state.get("players", 0))
	_ready_count = int(state.get("ready", 0))
	_loading = loading
	var auto_left := float(state.get("auto_left", -1.0))
	_auto_deadline_ms = now_ms + int(auto_left * 1000.0) - delay_ms if auto_left >= 0.0 else -1
	var result := ""
	if stage == STAGE_COUNTDOWN:
		_deadline_ms = now_ms + int(float(state.get("left", 0.0)) * 1000.0) - delay_ms
		if previous != STAGE_COUNTDOWN:
			_last_second = 0
			result = "countdown_started"
	elif stage == STAGE_LIVE and (previous == STAGE_COUNTDOWN or previous == STAGE_WARMUP):
		_go_until_ms = now_ms + int(GO_SECONDS * 1000.0)
		result = "match_start"
	return result


## Text for the clock and the chip under it while the match has not started ([] otherwise).
func clock_lines(now_ms: int) -> Array[String]:
	if stage == STAGE_COUNTDOWN:
		# The big number in the middle says how long; the clock only names the stage.
		return ["GET READY", ""] as Array[String]
	if stage != STAGE_WARMUP:
		return [] as Array[String]
	var chip := "%d/%d READY" % [_ready_count, _players]
	if _loading > 0:
		chip += "  •  %d LOADING" % _loading
	elif _auto_deadline_ms >= 0:
		chip += "  •  STARTS IN %d" % maxi(0, ceili(float(_auto_deadline_ms - now_ms) / 1000.0))
	return ["WARM-UP", chip] as Array[String]


func seconds_left(now_ms: int) -> int:
	return maxi(0, ceili(float(_deadline_ms - now_ms) / 1000.0))


## Call every frame. `can_show` is false while a menu or a results screen is in front.
## Returns "tick" each time a new countdown number appears, otherwise "".
func update(now_ms: int, can_show: bool) -> String:
	if not is_instance_valid(root):
		return ""
	var sound := ""
	ready_button.visible = can_show and active()
	if ready_button.visible:
		var caption := "READY  ✓" if own_ready else "READY"
		if ready_button.get("caption") != caption:
			ready_button.set("caption", caption)
			ready_button.set("selected", own_ready)
	var number := ""
	if stage == STAGE_COUNTDOWN:
		var second := seconds_left(now_ms)
		if second > 0:
			number = str(second)
			if second != _last_second:
				_last_second = second
				sound = "tick"
	elif now_ms < _go_until_ms:
		number = "GO!"
	count_label.visible = can_show and not number.is_empty()
	caption_label.visible = count_label.visible and number != "GO!"
	if count_label.visible and count_label.text != number:
		count_label.text = number
		caption_label.text = "MATCH STARTS"
	return sound
