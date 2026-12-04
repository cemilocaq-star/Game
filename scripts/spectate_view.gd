extends Node
## Kill cam and spectate for the local player while dead. It owns the camera and the three bits of HUD
## (kill banner, "spectating" line, previous/next buttons). Who is watched is decided by spectator.gd.
##
## The camera sits at the watched player's eyes and looks where they look (smoothed), so the kill cam
## shows what the killer saw. It never moves the local player or sends anything to the server.

const SPECTATOR := preload("res://scripts/spectator.gd")
const THEME := preload("res://scripts/ui/ui_theme.gd")
const HUD := preload("res://scripts/ui/game_hud.gd")

const EYE_FORWARD := 0.22

signal target_changed(peer_id: int)

var active := false
var target_peer := -1
var camera: Camera3D
var states: Dictionary = {}          # peer id -> latest state of REMOTE players (owned by main.gd)
var remotes: Dictionary = {}         # peer id -> remote player node (owned by main.gd)
var local_team := ""
var _yaw := 0.0
var _pitch := 0.0
var _dead_for := 0.0
var _banner: Label
var _hint: Label
var _prev_button: Button
var _next_button: Button
var _return_camera: Camera3D


func setup(hud_root: Control, world: Node3D, shared_states: Dictionary, shared_remotes: Dictionary) -> void:
	states = shared_states
	remotes = shared_remotes
	camera = Camera3D.new()
	camera.name = "SpectateCamera"
	camera.fov = 80.0
	camera.near = 0.05
	camera.far = 300.0
	camera.cull_mask = 1 # the same world layer the player camera draws (no first-person weapon layer)
	world.add_child(camera)
	_banner = HUD.label(hud_root, "", THEME.SIZE_L, THEME.DANGER, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	_banner.name = "KillCamBanner"
	HUD.place(_banner, 0.5, 0.0, -360.0, 78.0, 720.0, 34.0)
	_hint = HUD.label(hud_root, "", THEME.SIZE_M, THEME.INK, "semibold", HORIZONTAL_ALIGNMENT_CENTER)
	_hint.name = "SpectateHint"
	HUD.place(_hint, 0.5, 1.0, -360.0, -92.0, 720.0, 30.0)
	_prev_button = _arrow_button(hud_root, "SpectatePrev", "<", 0.5, -250.0)
	_next_button = _arrow_button(hud_root, "SpectateNext", ">", 0.5, 206.0)
	_prev_button.pressed.connect(func(): cycle(-1))
	_next_button.pressed.connect(func(): cycle(1))
	_show_ui(false)


func _arrow_button(hud_root: Control, node_name: String, text: String, anchor_x: float, left: float) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 22)
	hud_root.add_child(button)
	HUD.place(button, anchor_x, 1.0, left, -98.0, 44.0, 42.0)
	return button


func _show_ui(visible_now: bool) -> void:
	for control: Control in [_banner, _hint, _prev_button, _next_button]:
		if is_instance_valid(control):
			control.visible = visible_now


## Starts watching after a death. `killer_peer` 0 means nobody killed the player.
func begin(killer_peer: int, killer_name: String, weapon_name: String, metres: float, player_camera: Camera3D, team_id: String) -> void:
	local_team = team_id
	_return_camera = player_camera
	var list := SPECTATOR.candidates(states, local_team)
	var first := SPECTATOR.first_target(killer_peer, states, list)
	if killer_peer > 0 and not killer_name.is_empty():
		_banner.text = SPECTATOR.killer_line(killer_name, weapon_name, metres)
	else:
		_banner.text = "K.O."
	if first == -1:
		# Nobody to watch (alone in the room): leave the normal camera and just show the banner.
		active = false
		_show_ui(false)
		_banner.visible = true
		return
	active = true
	_dead_for = 0.0
	_set_target(first)
	_show_ui(true)
	_prev_button.visible = list.size() > 1
	_next_button.visible = list.size() > 1
	camera.make_current()


func end() -> void:
	if not active and not (is_instance_valid(_banner) and _banner.visible):
		return
	active = false
	target_peer = -1
	_show_ui(false)
	if is_instance_valid(_return_camera) and _return_camera.is_inside_tree():
		_return_camera.make_current()


func cycle(direction: int) -> void:
	if not active:
		return
	var list := SPECTATOR.candidates(states, local_team)
	var next := SPECTATOR.step(list, target_peer, direction)
	if next != -1 and next != target_peer:
		_set_target(next)
	_prev_button.visible = list.size() > 1
	_next_button.visible = list.size() > 1


func _set_target(peer: int) -> void:
	target_peer = peer
	_dead_for = 0.0
	var state: Dictionary = states.get(peer, {})
	# A new target is shown looking where it looks right away (no swing from the previous one).
	_yaw = float(state.get("yaw", _yaw))
	_pitch = float(state.get("pitch", 0.0))
	var who := str(state.get("display_name", "Player"))
	var controls := "TAP < > TO SWITCH" if DisplayServer.is_touchscreen_available() else "LEFT CLICK next  •  RIGHT CLICK previous"
	_hint.text = "SPECTATING  %s     %s" % [who.to_upper(), controls]
	target_changed.emit(peer)


func _process(delta: float) -> void:
	if not active:
		return
	var state: Dictionary = states.get(target_peer, {})
	if state.is_empty():
		_dead_for += delta
	elif bool(state.get("dead", false)):
		_dead_for += delta
	else:
		_dead_for = 0.0
	if SPECTATOR.needs_new_target(target_peer, states, _dead_for):
		var list := SPECTATOR.candidates(states, local_team)
		var next := SPECTATOR.step(list, target_peer, 1)
		if next == -1:
			# Everybody else is gone or dead: stay on the last known view.
			_hint.text = "NO ONE LEFT TO WATCH"
			return
		_set_target(next)
		state = states.get(target_peer, {})
	var remote = remotes.get(target_peer)
	var position := Vector3.ZERO
	if is_instance_valid(remote):
		position = remote.global_position
	else:
		position = state.get("position", camera.global_position)
	_yaw = lerp_angle(_yaw, float(state.get("yaw", _yaw)), clampf(delta * 14.0, 0.0, 1.0))
	_pitch = lerpf(_pitch, float(state.get("pitch", 0.0)), clampf(delta * 14.0, 0.0, 1.0))
	var pose := SPECTATOR.eye_pose(position, _yaw, _pitch, bool(state.get("sliding", false)))
	# A little ahead of the eyes so the camera is outside the watched player's own head.
	var origin: Vector3 = pose.origin + pose.basis * Vector3(0.0, 0.0, -EYE_FORWARD)
	camera.global_transform = Transform3D(pose.basis, origin)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			cycle(1)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			cycle(-1)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_RIGHT:
			cycle(1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_LEFT:
			cycle(-1)
			get_viewport().set_input_as_handled()
