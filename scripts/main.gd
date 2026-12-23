extends Node3D

const COMPETITIVE_THEME := preload("res://scripts/competitive_theme.gd")

const GRENADE_PHYSICS := preload("res://scripts/grenade_physics.gd")
const ARSENAL_PREVIEW := preload("res://scripts/arsenal_preview.gd")
const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const PRACTICE_BOTS := preload("res://scripts/bots/practice_bots.gd")
const SFX_DIRECTOR = preload("res://scripts/sfx_director.gd")
const WEAPON_AUDIO = preload("res://scripts/weapon_audio.gd")
const WORLD_AUDIO = preload("res://scripts/world_audio.gd")
const BACKEND_SCRIPT = preload("res://scripts/oxenwar_supabase.gd")
const MENU_SCRIPT = preload("res://scripts/oxenwar_menu.gd")
const NETWORK_SCRIPT = preload("res://scripts/oxenwar_network.gd")
const LAN_DISCOVERY := preload("res://scripts/lan_discovery.gd")
const EMOTE_CATALOG := preload("res://scripts/emote_catalog.gd")
const SERVER_LIST := preload("res://scripts/server_list.gd")
const SERVER_STATUS := preload("res://scripts/server_status.gd")
const LAN_HOST := preload("res://scripts/lan_host.gd")
const SUNSHINE_FX := preload("res://scripts/sunshine_fx.gd")
const STAMPEDE_FX := preload("res://scripts/ox/ox_stampede_fx.gd")
const OX_STAMPEDE := preload("res://scripts/ox/ox_stampede.gd")
const OX_TOWN := preload("res://scripts/ox/ox_town.gd")
const NOTICE_CENTER := preload("res://scripts/ui/notice_center.gd")
## How close (m) to a site or the planted core the "plant / defuse" prompt appears; the server checks 3.0.
const OBJECTIVE_REACH := 3.2
## A little more than the server's BombCarry.PICKUP_RANGE (2.5): the button shows when the request can succeed.
const CORE_PICKUP_REACH := 2.3
var _sunshine_fx: Node3D
var _stampede_fx: Node3D
## Clock, bell, tower crests and tribune crowd of the Citadel (client-only decoration, see scripts/ox/ox_town.gd).
var _town: Node3D
var _touch_state_buttons: Dictionary = {}
var _sunshine_hit := false
const EVENT_FX_SCRIPT = preload("res://scripts/oxenwar_event_fx.gd")
const COMBAT_FX_SCRIPT = preload("res://scripts/combat_fx.gd")
const CROSSHAIR_SCRIPT = preload("res://scripts/crosshair_overlay.gd")
const PAUSE_MENU_SCRIPT = preload("res://scripts/pause_menu.gd")
const PERF_PROBE = preload("res://scripts/perf_probe.gd")
const USER_SETTINGS = preload("res://scripts/user_settings.gd")
const LOOK_CONTROL = preload("res://scripts/look_control.gd")
const MAP_WORLD_SCRIPT = preload("res://scripts/map_world_builder.gd")
const FOOTSTEPS = preload("res://scripts/footstep_audio.gd")
const AUDIO_BUSES = preload("res://scripts/audio_buses.gd")
const ROOM_ACOUSTICS_DRIVER = preload("res://scripts/room_acoustics_driver.gd")
const ARENA_LAYOUT := preload("res://scripts/arena_layout.gd")
const MAP_OCCLUDERS := preload("res://scripts/map_occluders.gd")
const MAP_NAMES := ARENA_LAYOUT.MAP_NAMES
const REMOTE_PLAYER_SCRIPT = preload("res://scripts/oxenwar_remote_player.gd")
const UI_THEME := preload("res://scripts/ui/ui_theme.gd")
const UI_ICONS := preload("res://scripts/ui/ui_icons.gd")
const UI_PLATFORM := preload("res://scripts/ui/ui_platform.gd")
const ENERGY_CORE_VISUAL := preload("res://scripts/objective/energy_core_visual.gd")
const SCALED_ROOT := preload("res://scripts/ui/scaled_root.gd")
const GAME_HUD := preload("res://scripts/ui/game_hud.gd")
const LOBBY_PANEL := preload("res://scripts/ui/lobby_panel.gd")
const SCOREBOARD_PANEL := preload("res://scripts/ui/scoreboard_panel.gd")
const SPECTATE_VIEW := preload("res://scripts/spectate_view.gd")
const WEAPON_SKINS := preload("res://scripts/weapon_skins.gd")
const VOTE_PANEL := preload("res://scripts/ui/vote_panel.gd")
const TIME_OF_DAY := preload("res://scripts/time_of_day.gd")
const PLAYER_REPORTS := preload("res://scripts/player_reports.gd")
const RESULTS_SCREEN := preload("res://scripts/ui/results_screen.gd")
const LOADING_SCREEN := preload("res://scripts/ui/loading_screen.gd")
const MATCH_START_VIEW := preload("res://scripts/ui/match_start_view.gd")
const RESOURCE_PREWARM := preload("res://scripts/resource_prewarm.gd")
const HUD_PLATE := preload("res://scripts/ui/hud_plate.gd")
const KILL_FEED_ENTRY := preload("res://scripts/ui/kill_feed_entry.gd")
## Must match the server's grenade cooldown in oxenwar_network.gd (_server_throw_grenade).
const GRENADE_COOLDOWN_MS := 5000
const MAP_SKY_PALETTES := [
	[Color("#2F5F8F"), Color("#E3B887")]
]
var _arena_sky: ProceduralSkyMaterial
var local_player_name := "Player"
var local_admin_authorized := false
var pending_launch_action := "quick_match"
var pending_launch_room_code := ""
var launch_server_host := ""
## Guest session: no account, the display name is the whole identity (open servers only).
var launch_as_guest := false
var lan_host: Node
var _guest_fallback_tried := false
var _connection_error_toast_shown := false
var player_profile: Dictionary = {}
var backend: Node
## Loading screen and match start. The screen is only shown when the identity came from the real menu;
## tests that replace `_request_player_identity` build the world at once, as before.
var _use_loading_screen := false
var _loading: CanvasLayer
var _is_loading := false
var _world_built := false
var _room_joined := false
var _offline := false
var _practice: Node ## offline bots (scripts/bots/practice_bots.gd), only while there is no online room
var _room_code := ""
var _loaded_sent_room := ""
var _match_start = MATCH_START_VIEW.new()
var _prewarmed: Array[Resource] = []
const ROUND_SECONDS := 300.0
const SPRINT_STICK_EDGE := 0.9
const DASH_DOUBLE_TAP_MS := 280

class MobileJoystick extends Control:
	signal vector_changed(value: Vector2)
	var _finger_index := -1
	var _value := Vector2.ZERO

	func _ready() -> void:
		custom_minimum_size = Vector2(164, 164)
		mouse_filter = Control.MOUSE_FILTER_STOP
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			if event.pressed and not event.canceled and _finger_index == -1:
				_finger_index = event.index
				_update_stick(event.position)
			elif event.index == _finger_index and (not event.pressed or event.canceled):
				_finger_index = -1
				_set_stick(Vector2.ZERO)
		elif event is InputEventScreenDrag and event.index == _finger_index:
			_update_stick(event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_finger_index = 0
				_update_stick(event.position)
			else:
				_finger_index = -1
				_set_stick(Vector2.ZERO)
		elif event is InputEventMouseMotion and _finger_index == 0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_update_stick(event.position)
		accept_event()

	func _update_stick(point: Vector2) -> void:
		var radius := minf(size.x, size.y) * 0.38
		var offset := (point - size * 0.5) / maxf(radius, 1.0)
		if offset.length() > 1.0:
			offset = offset.normalized()
		if offset.length() < 0.12:
			offset = Vector2.ZERO
		_set_stick(offset)

	func _set_stick(value: Vector2) -> void:
		_value = value
		vector_changed.emit(_value)
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			_finger_index = -1
			_set_stick(Vector2.ZERO)

	func _exit_tree() -> void:
		_finger_index = -1
		_value = Vector2.ZERO
		Input.action_release("move_left")
		Input.action_release("move_right")
		Input.action_release("move_forward")
		Input.action_release("move_back")

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.38
		draw_circle(center, radius + 8.0, Color(0.015, 0.045, 0.075, 0.58))
		draw_arc(center, radius, 0.0, TAU, 72, Color(0.32, 0.78, 0.86, 0.72), 3.0, true)
		draw_arc(center, radius * 0.54, 0.0, TAU, 56, Color(0.38, 0.66, 0.74, 0.22), 1.5, true)
		var knob := center + _value * radius * 0.68
		draw_circle(knob + Vector2(0, 4), radius * 0.39, Color(0.0, 0.0, 0.0, 0.24))
		draw_circle(knob, radius * 0.36, Color(0.07, 0.62, 0.62, 0.94))
		draw_arc(knob, radius * 0.36, 0.0, TAU, 56, Color(0.65, 1.0, 0.96, 0.9), 2.0, true)

const EVENT_INTERVAL := 30.0
const EVENT_DURATION := 12.0

var player: ArcadePlayer
var sfx
var score_label: Label
var event_label: Label
var stamina_bar: Control
var health_bar: Control
var health_label: Label
var death_label: Label
var status_label: Label
var round_left := ROUND_SECONDS
var event_clock := EVENT_INTERVAL
var event_left := 0.0
var active_event := ""
var rng := RandomNumberGenerator.new()
var hud_layer: CanvasLayer
var _round_finished := false
var _active_bomb_fuse := -1.0
var progression: ProgressionManager
var graphics: GraphicsManager
var graphics_option: OptionButton
var arena_meshes: Array[MeshInstance3D] = []
var arena_colors: Array[Color] = []
var map_extras: Array[Node3D] = []
var _water_effects: Node3D
var _relief: Node3D

var arena_bodies: Array[Node] = []
var _touch_aim_button: Button
var active_map_index := 0
var selected_game_mode := "ffa"
var selected_map_index := 0
var _client_grenade_visuals: Dictionary = {}
var _last_objective_result := ""
var _objective_core_visual: Node3D
var _objective_core_site := ""
var admin_available := false
var admin_panel: PanelContainer
var admin_hint: Label
var network: Node
var event_fx: Node3D
var network_status_label: Label
var network_host_input: LineEdit
var room_code_input: LineEdit
var friend_name_input: LineEdit
var room_status_label: Label
var remote_players: Dictionary = {}
## Latest server state of every other player, by peer id (kill cam, spectate and the report list use it).
var _remote_states: Dictionary = {}
var spectate: Node
var _scoreboard_pinned := false
var _tab_down_ms := 0
var report_picker: Control
var _report_target_peer := 0
const TAB_PEEK_MS := 280
## The round/vote state the server sent last (time of day, round number, vote options and counts).
var _round_no_seen := 1
var _time_of_day_shown := ""
var _vote_state: Dictionary = {}
var _vote_state_at_ms := 0
var _my_vote := -1
var _vote_refresh_accum := 0.0
## Skin chosen per weapon (weapon id -> skin id), saved in the user settings and sent to the server.
var _weapon_skins: Dictionary = {}
var _skin_flow: HFlowContainer
var _skin_buttons: Dictionary = {}
var _vote_panel: Dictionary = {}
var _results_overlay: Control
## A stale snapshot from the finished round must not end the new round again.
var _ignore_round_end_until_ms := 0
const LOCAL_MATCH_PLAYER := 0
var match_stats: Dictionary = {}
var kill_feed_container: VBoxContainer
var scoreboard_panel: Control
var scoreboard_rows: VBoxContainer
var scoreboard_local_stats: Label
var scoreboard_hint: Label
var active_room_mode := "ffa"
var round_match_xp := 0
var hill_points_red := 0.0
var hill_points_blue := 0.0
var hill_control := 0.0
var objective_label: Label
var money_label: Label
## Short messages under the clock (notice_center.gd).
var _notices: NOTICE_CENTER
## Last kill streak announced on this screen, and the mastery the scoreboard shows.
var _streak_seen := 0
var _blaster_mastery_xp := 0
var _grenade_mastery_xp := 0
## What the server last said about the bomb (demolition and competitive rooms).
var _objective := {}
var equipped_weapon_label: Label
var arsenal_panel: Control
var _arsenal_preview: SubViewportContainer
var _arsenal_weapon_label: Label
var _arsenal_choice := ""
var _arsenal_equip: Button
var emote_wheel: Control
# Script-defined overlays (crosshair_overlay.gd / pause_menu.gd); left untyped so their
# own methods and signals resolve at runtime without a class_name.
var crosshair
var pause_menu
var _perf_probe
# -1 = no authoritative state seen yet (avoids a false hit marker on the first snapshot).
var _prev_local_hits := -1
var _prev_local_kills := -1
var _local_team_id := ""
var _aim_assist_strength := 0.0
var _prev_local_headshots := -1
var _prev_local_dead := false
var _prev_local_health := -1.0
var emote_wheel_button: Button
var _ui_root: Control
var team_label: Label
var round_label: Label
var event_icon: TextureRect
var weapon_icon: TextureRect
var grenade_button: Button
var lobby_button: Button
var lobby_panel: Control
var _arsenal_buttons: Dictionary = {}
var _touch_use_button: Button
var _touch_drop_button: Button
var _local_peer_override := 0
var _dropped_core_marker: Node3D
var _last_touch_jump_ms := 0
var _grenade_used_ms := -100000
## Round-based competitive match state from the server (CompetitiveMatch.to_dict), the local bank and loadout.
var _comp: Dictionary = {}
var _comp_phase := ""
var _comp_phase_left := 0.0
var _comp_money := 0
var _comp_owned: Array[String] = []
const COMPETITIVE_HUD := preload("res://scripts/competitive_hud.gd")
const WEAPON_CATALOG := preload("res://scripts/weapon_catalog.gd")
const WEAPON_ORDER: Array[String] = WEAPON_CATALOG.ORDER

const RANK_THRESHOLDS := [
	{"id":"bronze", "xp":0, "color":Color("#B87945")},
	{"id":"silver", "xp":500, "color":Color("#B9C5D1")},
	{"id":"gold", "xp":1500, "color":Color("#F0C65A")},
	{"id":"platinum", "xp":3500, "color":Color("#58D6D0")},
	{"id":"diamond", "xp":7000, "color":Color("#65AFFF")},
	{"id":"master", "xp":12000, "color":Color("#C18AFF")}
]

const EVENT_NAMES := {
	"SUNSHINE": "LEBRON JAMES: YOU ARE MY SUNSHINE",
	"OX_STAMPEDE": "OX STAMPEDE!",
	"BIG_HEAD": "THE BIG HEAD INCIDENT",
	"REVERSE_PANIC": "REVERSE CONTROLS PANIC",
	"DUCK_PARADE": "DUCK PARADE!",
	"PINK_SKY": "PINK SKY!",
	"CONFETTI_STORM": "CONFETTI STORM!",
	"LOW_GRAVITY": "LOW GRAVITY!",
	"BONK_MODE": "BONK MODE — SPEED BOOST!",
	"NPC_MODE": "NPC MODE — SIDE QUEST ENERGY",
	"DUCK_EXE": "DUCK.EXE HAS STOPPED RESPONDING",
	"METEOR_SHOWER": "METEOR SHOWER!",
	"ICE_WORLD": "ICE WORLD!",
	"FREEZE_FRAME": "FREEZE FRAME — MOVEMENT PAUSED",
	"DOUBLE_XP": "DOUBLE XP!"
}

func _ready() -> void:
	if OS.get_cmdline_user_args().has("--server"):
		_start_dedicated_server()
		return
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)
	rng.randomize()
	await _request_player_identity()
	await _open_loading_screen()
	progression = ProgressionManager.new()
	add_child(progression)
	progression.level_up.connect(_on_level_up)
	graphics = GraphicsManager.new()
	graphics.load_settings()
	graphics.quality_changed.connect(_refresh_graphics_materials)
	USER_SETTINGS.apply_master_volume(USER_SETTINGS.master_volume())
	AUDIO_BUSES.ensure()
	if not OS.get_cmdline_user_args().has("--server"):
		add_child(ROOM_ACOUSTICS_DRIVER.new())
	_setup_input()
	await _loading_step("Lighting the district", 0.15)
	_build_environment()
	await _loading_step("Building the map", 0.3)
	_build_arena()
	await _loading_step("Preparing soldiers and weapons", 0.55)
	event_fx = EVENT_FX_SCRIPT.new()
	event_fx.name = "OxenWarEventFX"
	add_child(event_fx)
	_spawn_player()
	player.look_sensitivity = USER_SETTINGS.look_sensitivity()
	player.load_input_settings()
	if _is_loading:
		player.ui_blocked = true
	_start_multiplayer_client()
	_build_hud()
	_update_hud()
	if _is_loading:
		# The server is being reached while the models and shaders are prepared.
		_prewarmed = await RESOURCE_PREWARM.run(self, player.view_camera(), func(part: float):
			if is_instance_valid(_loading):
				_loading.step("", 0.55 + 0.3 * part))
	var heartbeat := Timer.new()
	heartbeat.name = "OnlinePresenceHeartbeat"
	heartbeat.wait_time = 30.0
	heartbeat.autostart = true
	heartbeat.timeout.connect(_send_presence_heartbeat)
	add_child(heartbeat)
	_send_presence_heartbeat()
	_world_built = true
	_check_loading_done()

## ---- Loading screen ---------------------------------------------------------------------------------

func _open_loading_screen() -> void:
	if not _use_loading_screen:
		return
	_is_loading = true
	_loading = LOADING_SCREEN.new()
	add_child(_loading)
	_loading.describe(_map_name(), selected_game_mode)
	_loading.skipped.connect(func():
		_offline = true
		_check_loading_done())
	# Let it reach the screen before the first heavy step.
	await get_tree().process_frame
	await get_tree().process_frame

## Says what comes next and gives the screen a frame to show it.
func _loading_step(text: String, progress: float) -> void:
	if not _is_loading or not is_instance_valid(_loading):
		return
	_loading.step(text, progress)
	await get_tree().process_frame

## The screen closes when the world is built and either the server has put the player in a room or
## there is no server to wait for.
func _check_loading_done() -> void:
	if not _is_loading or not _world_built or not (_room_joined or _offline):
		return
	_is_loading = false
	if is_instance_valid(_loading):
		_loading.finish()
	_loading = null
	if is_instance_valid(player):
		player.ui_blocked = false
	_report_match_loaded()
	if _offline and not _room_joined:
		_start_practice()

## Tells the server this player can see the match (once per room).
func _report_match_loaded() -> void:
	if _is_loading or _room_code.is_empty() or _loaded_sent_room == _room_code or _match_start.stage.is_empty():
		return
	if is_instance_valid(network) and network.is_authenticated and network.has_method("request_match_loaded"):
		_loaded_sent_room = _room_code
		network.request_match_loaded()

## ---- Warm-up and countdown ---------------------------------------------------------------------------

## A full room state from the server: show warm-up / countdown and apply its movement rules.
func _apply_prematch(state: Dictionary) -> void:
	var code := str(state.get("code", ""))
	if code != _room_code:
		_room_code = code
		_match_start.stage = ""
	var own := false
	var loading := 0
	var own_id := str(network.local_user_id) if is_instance_valid(network) and "local_user_id" in network else ""
	for member in state.get("members", []):
		if bool(member.get("loading", false)):
			loading += 1
		if str(member.get("user_id", "")) == own_id:
			own = bool(member.get("ready", false))
	var delay := int(network.round_trip_ms() * 0.5) if is_instance_valid(network) and network.has_method("round_trip_ms") else 0
	var change: String = _match_start.apply(state.get("prematch", {}), own, loading, Time.get_ticks_msec(), delay)
	if _match_start.active() and state.has("mode"):
		active_room_mode = str(state.get("mode"))
	if change == "match_start":
		_on_match_start()
	if not code.is_empty():
		_room_joined = true
		_stop_practice()
		_check_loading_done()
		_report_match_loaded()

## ---- Offline practice (bots) ------------------------------------------------------------------------

## With no online room the arena is not empty: a 4 v 4 bot fight runs on this device only.
func _start_practice() -> void:
	if is_instance_valid(_practice) or not is_instance_valid(player) or OS.get_environment("OXENWAR_NO_BOTS") == "1":
		return
	if active_map_index != 0:
		return
	var level := str(USER_SETTINGS.read_value("practice", "bot_level", "normal"))
	_practice = PRACTICE_BOTS.new()
	_practice.name = "PracticeBots"
	add_child(_practice)
	_practice.setup(self, player, level)
	if not _practice.start():
		_practice.queue_free()
		_practice = null
		return
	player.offline_shot.connect(_practice.on_player_shot)
	_notice("PRACTICE vs BOTS • 4 v 4 • the match is offline", NOTICE_CENTER.IMPORTANT)

## An online room appeared (late connection): the bots leave.
## The new difficulty counts at once; the bots read it every time they act.
func _on_bot_level_changed(level: String) -> void:
	if is_instance_valid(_practice) and PRACTICE_BOTS.LEVELS.has(level):
		_practice.level = level

func _stop_practice() -> void:
	if not is_instance_valid(_practice):
		return
	_practice.stop()
	for bot in _practice.bots:
		var node: Node = remote_players.get(bot.id)
		if is_instance_valid(node):
			node.queue_free()
		remote_players.erase(bot.id)
		_remote_states.erase(bot.id)
		match_stats.erase(bot.id)
	match_stats.erase(LOCAL_MATCH_PLAYER)
	if is_instance_valid(player) and player.offline_shot.is_connected(_practice.on_player_shot):
		player.offline_shot.disconnect(_practice.on_player_shot)
	_practice.queue_free()
	_practice = null
	_queue_scoreboard_refresh()

## The practice fight's view of the local player, shaped like the server's state but without movement or
## stamina (those stay local): health, deaths, score and hit feedback only.
func _apply_practice_state(state: Dictionary) -> void:
	if not is_instance_valid(player):
		return
	player.score = int(state.get("score", player.score))
	_on_local_streak(int(state.get("kill_streak", 0)))
	_update_player_match_stats(local_player_name, state)
	_update_combat_feedback(state)
	player.apply_server_health(float(state.get("health", player.health)))
	player.set_combat_dead(bool(state.get("dead", false)))
	player.respawn_left = float(state.get("respawn_left", 0.0))
	if is_instance_valid(team_label):
		var team := str(state.get("team_id", ""))
		team_label.text = team.to_upper() if team in ["red", "blue"] else ""
		team_label.add_theme_color_override("font_color", UI_THEME.team_color(team) if team in ["red", "blue"] else UI_THEME.MUTED)
	_update_hud()

## Warm-up is over: clear what happened in it and mark the start.
func _on_match_start() -> void:
	match_stats.clear()
	_queue_scoreboard_refresh()
	if is_instance_valid(kill_feed_container):
		for entry in kill_feed_container.get_children():
			entry.queue_free()
	if is_instance_valid(sfx) and active_room_mode != "competitive":
		sfx.play("round_go")
	if is_instance_valid(_town):
		_town.round_start()

## What may be done right now, from both the competitive phase and the countdown.
func _apply_movement_locks() -> void:
	if not is_instance_valid(player):
		return
	var counting: bool = _match_start.counting_down()
	player.movement_locked = COMPETITIVE_HUD.movement_locked(_comp_phase) or (counting and active_room_mode != "competitive")
	player.combat_locked = COMPETITIVE_HUD.combat_locked(_comp_phase) or counting

func _on_ready_pressed(ready: bool) -> void:
	if is_instance_valid(network) and network.has_method("request_match_ready"):
		network.request_match_ready(ready)

func _request_player_identity() -> void:
	backend = BACKEND_SCRIPT.new()
	backend.name = "OxenWarBackend"
	add_child(backend)
	var restored: Dictionary = await backend.restore_session()
	var menu = MENU_SCRIPT.new()
	menu.name = "OxenWarMainMenu"
	add_child(menu)
	await menu.configure(backend, restored, _configured_server_host())
	var identity: Dictionary = await menu.play_requested
	local_player_name = str(identity.get("display_name", "Player"))
	player_profile = identity.get("profile", {})
	local_admin_authorized = bool(identity.get("is_admin", false))
	pending_launch_action = str(identity.get("launch_action", "quick_match"))
	pending_launch_room_code = str(identity.get("room_code", ""))
	selected_game_mode = str(identity.get("game_mode", "ffa"))
	selected_map_index = ARENA_LAYOUT.sanitize_map(int(identity.get("map_index", 0)))
	launch_server_host = str(identity.get("server_host", "")).strip_edges()
	launch_as_guest = bool(identity.get("guest", false))
	_use_loading_screen = true
	menu.queue_free()

func _send_presence_heartbeat() -> void:
	if is_instance_valid(backend) and not str(backend.user_id).is_empty():
		await backend.update_presence()
		if is_instance_valid(network):
			network.update_access_token(str(backend.access_token))

func _start_dedicated_server() -> void:
	# Dedicated server builds the same collision arena before accepting players.
	graphics = GraphicsManager.new()
	graphics.load_settings()
	_build_arena()
	network = NETWORK_SCRIPT.new()
	network.name = "OxenWarNet"
	add_child(network)
	if not network.start_server(OS.get_cmdline_user_args().has("--open")):
		get_tree().quit(1)
		return
	if OS.get_cmdline_user_args().has("--smoke-test"):
		print("OxenWar dedicated server smoke test passed")
		get_tree().quit()

func _configured_server_host() -> String:
	if not launch_server_host.is_empty():
		return launch_server_host
	var host := OS.get_environment("OXENWAR_SERVER_HOST").strip_edges()
	if host.is_empty():
		host = str(ProjectSettings.get_setting("oxenwar/server_host", "")).strip_edges()
	return host

func _start_multiplayer_client() -> void:
	network = NETWORK_SCRIPT.new()
	network.name = "OxenWarNet"
	add_child(network)
	network.player_state_received.connect(_on_remote_player_state)
	network.blaster_fx_received.connect(_on_blaster_fx_received)
	network.pellet_fx_received.connect(_on_pellet_fx_received)
	network.grenade_spawn_received.connect(_on_grenade_spawn_received)
	network.grenade_exploded_received.connect(_on_grenade_exploded_received)
	network.kill_feed_received.connect(_on_kill_feed_received)
	network.killstreak_received.connect(_on_killstreak_received)
	network.player_disconnected.connect(_on_remote_player_left)
	network.connection_status_changed.connect(_on_network_status_changed)
	network.authentication_changed.connect(_on_network_authentication_changed)
	network.local_state_received.connect(_on_authoritative_local_state)
	network.room_state_changed.connect(_on_network_room_state)
	network.report_result_received.connect(_on_report_result)
	network.skins_confirmed.connect(_on_skins_confirmed)
	network.invite_received.connect(_on_room_invite_received)
	network.set_local_player(player, local_player_name, player.cosmetic_color)
	var target := await _resolve_server_target()
	var host := str(target.get("host", ""))
	if host.is_empty():
		_offline = true
		_check_loading_done()
		return
	if is_instance_valid(_loading):
		_loading.step("Joining the match", 0.92)
	if is_instance_valid(network_host_input):
		network_host_input.text = host
	if bool(target.get("guest", false)):
		network.connect_as_guest(host, local_player_name)
	else:
		network.connect_to_server(host, str(backend.access_token))

func _is_signed_in() -> bool:
	return is_instance_valid(backend) and not str(backend.access_token).is_empty() and not launch_as_guest

## Where to play, in this order, with nothing typed:
##   1. an address the player typed or configured (advanced option)
##   2. the Supabase server directory (signed-in players)
##   3. an open server on this network, found by LAN discovery (and by room code when joining)
##   4. a default hosted server from the project settings, if it answers
##   5. CREATE ROOM only: host the room on this device (lan_host.gd) so friends can join by code
## Returns {host, guest}. An empty host means offline training.
func _resolve_server_target() -> Dictionary:
	var signed_in := _is_signed_in()
	var manual := _configured_server_host()
	if not manual.is_empty():
		return {"host": manual, "guest": not signed_in}
	if is_offline_only():
		# OXENWAR_OFFLINE=1 (the automated tests set it): no directory, LAN or hosted-list lookup at all, so a
		# test run can never reach the live service. CREATE ROOM still hosts on this device; anything else
		# opens the offline training arena.
		if pending_launch_action == "create_room" and _start_lan_host():
			return {"host": "127.0.0.1", "guest": true}
		_on_network_status_changed("Offline mode")
		pending_launch_action = "practice"
		return {"host": "", "guest": false}
	var code := pending_launch_room_code.strip_edges().to_upper() if pending_launch_action == "join_room" else ""
	if backend != null:
		if not code.is_empty():
			_on_network_status_changed("Looking for room %s..." % code)
			var room_lookup: Dictionary = await backend.find_room_server(code)
			if room_lookup.get("ok", false):
				return {"host": str(room_lookup.get("host", "")), "guest": not signed_in}
		else:
			_on_network_status_changed("Finding a server...")
			var found: Dictionary = await backend.find_server()
			if found.get("ok", false):
				var found_host := str(found.get("host", ""))
				if bool(found.get("stale", false)):
					await _wake_server(found_host)
				if await _server_is_compatible(found_host):
					return {"host": found_host, "guest": not signed_in}
	_on_network_status_changed("Looking for servers on this network...")
	var servers: Array = await LAN_DISCOVERY.scan(get_tree(), 1.2, LAN_DISCOVERY.PORT, code)
	if not code.is_empty():
		var room_server: Dictionary = LAN_DISCOVERY.find_room(servers, code)
		if not room_server.is_empty():
			return {"host": LAN_DISCOVERY.address_of(room_server), "guest": true}
	elif not servers.is_empty():
		return {"host": LAN_DISCOVERY.address_of(LAN_DISCOVERY.best_server(servers)), "guest": true}
	var candidates := await _remote_server_list()
	for fallback in _default_servers():
		if not candidates.has(fallback):
			candidates.append(fallback)
	for default_server in candidates:
		_on_network_status_changed("Trying %s..." % default_server)
		if await _probe_server(default_server):
			return {"host": default_server, "guest": not signed_in}
	if pending_launch_action == "create_room":
		if _start_lan_host():
			_notice("ROOM HOSTED ON THIS DEVICE • friends on the same Wi-Fi only need the room code", NOTICE_CENTER.IMPORTANT)
			return {"host": "127.0.0.1", "guest": true}
	if not code.is_empty():
		_notice("ROOM %s NOT FOUND • check the code; the host must be on the same Wi-Fi or online" % code, NOTICE_CENTER.IMPORTANT)
		_on_network_status_changed("Room %s not found" % code)
	else:
		_notice("NO ONLINE SERVER • offline training arena", NOTICE_CENTER.IMPORTANT)
		_on_network_status_changed("No online server found")
	pending_launch_action = "practice"
	return {"host": "", "guest": false}

## True when the environment says the game must not look for any server (OXENWAR_OFFLINE=1). A typed or
## configured server address still wins; this only switches the automatic lookup off.
static func is_offline_only() -> bool:
	return OS.get_environment("OXENWAR_OFFLINE") == "1"

func _default_servers() -> PackedStringArray:
	var configured: Variant = ProjectSettings.get_setting("oxenwar/default_servers", PackedStringArray())
	var result := PackedStringArray()
	if typeof(configured) == TYPE_PACKED_STRING_ARRAY or typeof(configured) == TYPE_ARRAY:
		for item in configured:
			var value := str(item).strip_edges()
			if not value.is_empty():
				result.append(value)
	return result

## Hosted server addresses live in servers.json on GitHub, so a moved or replaced server only needs that file
## edited, not a new APK. The last good list is cached in user:// for offline starts.
func _remote_server_list() -> PackedStringArray:
	var urls: Variant = ProjectSettings.get_setting("oxenwar/server_list_urls", PackedStringArray())
	var found := PackedStringArray()
	for url in urls:
		var request := HTTPRequest.new()
		request.timeout = 6.0
		add_child(request)
		if request.request(str(url)) == OK:
			var response: Array = await request.request_completed
			if int(response[1]) == 200:
				found = SERVER_LIST.parse((response[3] as PackedByteArray).get_string_from_utf8())
		request.queue_free()
		if not found.is_empty():
			var cache := FileAccess.open("user://server_list.json", FileAccess.WRITE)
			if cache != null:
				cache.store_string(JSON.stringify({"servers": Array(found)}))
			return found
	if FileAccess.file_exists("user://server_list.json"):
		return SERVER_LIST.parse(FileAccess.get_file_as_string("user://server_list.json"))
	return found

## One quick HTTP request to a hosted server's /health page. Free plans sleep, so a slow answer is waited for.
func _probe_server(host: String) -> bool:
	if not host.begins_with("wss://"):
		return true
	_on_network_status_changed("Waking the server (up to a minute)...")
	var request := HTTPRequest.new()
	request.timeout = 50.0
	add_child(request)
	var status := 0
	var body := ""
	if request.request("https://" + host.trim_prefix("wss://") + "/status") == OK:
		var response: Array = await request.request_completed
		status = int(response[1])
		body = (response[3] as PackedByteArray).get_string_from_utf8()
	request.queue_free()
	if status < 200 or status >= 300:
		return false
	return _status_allows_play(status, body)

## Can this game play on that server? (protocol number, full, stuck). Unknown answers never block.
func _status_allows_play(code: int, body: String) -> bool:
	var verdict: Dictionary = SERVER_STATUS.check(code, body, NETWORK_SCRIPT.PROTOCOL_VERSION)
	if not bool(verdict.compatible):
		_on_network_status_changed(str(verdict.reason))
	return bool(verdict.compatible)

## A server found through the directory: one /status request before connecting (only for hosted wss:// servers).
func _server_is_compatible(host: String) -> bool:
	if not host.begins_with("wss://"):
		return true
	var request := HTTPRequest.new()
	request.timeout = 8.0
	add_child(request)
	var allowed := true
	if request.request("https://" + host.trim_prefix("wss://") + "/status") == OK:
		var response: Array = await request.request_completed
		if int(response[0]) == HTTPRequest.RESULT_SUCCESS:
			allowed = _status_allows_play(int(response[1]), (response[3] as PackedByteArray).get_string_from_utf8())
	request.queue_free()
	return allowed

func _start_lan_host() -> bool:
	if is_instance_valid(lan_host):
		return true
	lan_host = LAN_HOST.new()
	lan_host.name = "OxenWarLanHost"
	add_child(lan_host)
	if lan_host.start():
		return true
	lan_host.queue_free()
	lan_host = null
	return false

## Free hosting plans put idle servers to sleep; one HTTP request wakes them (this can take a minute).
func _wake_server(host: String) -> void:
	if not host.begins_with("wss://"):
		return
	_on_network_status_changed("Waking the server (up to a minute)...")
	var request := HTTPRequest.new()
	request.timeout = 75.0
	add_child(request)
	if request.request("https://" + host.trim_prefix("wss://") + "/health") == OK:
		await request.request_completed
	request.queue_free()

func _on_network_status_changed(message: String) -> void:
	if is_instance_valid(network_status_label):
		network_status_label.text = "MULTIPLAYER • " + message
	if _is_loading and is_instance_valid(_loading):
		_loading.step(message)
	if message.begins_with("Room: "):
		# The server said no (full, ended, not found): stop waiting and say why.
		_show_meme_toast(message.trim_prefix("Room: "))
		if _is_loading:
			_offline = true
			_check_loading_done()

func _on_network_authentication_changed(authenticated: bool, message: String) -> void:
	if is_instance_valid(player) and authenticated:
		_connection_error_toast_shown = false
		# Predict locally using the shared movement rules. Server snapshots reconcile
		# the result and remain authoritative for health, rewards and room membership.
		player.set_physics_process(true)
		if pending_launch_action.is_empty():
			# A reconnect may already have restored the previous room on the server.
			# Only re-queue when no valid reconnect reservation was restored.
			if not network.session_restored_on_auth:
				network.request_quick_match(selected_game_mode, selected_map_index)
		else:
			match pending_launch_action:
				"create_room":
					network.request_create_room(true, selected_game_mode, selected_map_index)
				"join_room":
					network.request_join_room(pending_launch_room_code)
				_:
					network.request_quick_match(selected_game_mode, selected_map_index)
		pending_launch_action = ""
		network.request_set_skins(_weapon_skins)
	elif is_instance_valid(player) and not authenticated:
		_loaded_sent_room = ""
		player.set_physics_process(false)
		_release_all_touch_actions()
		if not _guest_fallback_tried and not network.is_guest_connection() and message.begins_with("Game ticket invalid") and is_instance_valid(network):
			# An open server (own PC, LAN) does not know Supabase tickets: join it as a guest instead.
			_guest_fallback_tried = true
			network.connect_as_guest(network.current_host(), local_player_name)
			return
		if not _connection_error_toast_shown:
			# Without a hint the player just stands frozen; tell them how to change the server.
			_connection_error_toast_shown = true
			_notice("CONNECTION PROBLEM • %s • open MENU > LEAVE MATCH to change the server" % message, NOTICE_CENTER.CRITICAL)
		_offline = true
		_check_loading_done()

func _on_authoritative_local_state(state: Dictionary) -> void:
	if not is_instance_valid(player):
		return
	var synced_weapon := str(state.get("equipped_weapon_id", WEAPON_CATALOG.DEFAULT_ID))
	if WEAPON_ORDER.has(synced_weapon):
		player.set_selected_weapon(synced_weapon)
		_refresh_weapon_card(synced_weapon)
	# The local player predicts its own movement; the server only corrects real disagreement
	# (and never overwrites the camera yaw, which used to make mouse-look rubber-band).
	if is_instance_valid(network):
		network.reconcile_local_player(state)
	player.score = int(state.get("score", player.score))
	_on_local_streak(int(state.get("kill_streak", 0)))
	_blaster_mastery_xp = int(state.get("blaster_mastery_xp", _blaster_mastery_xp))
	_grenade_mastery_xp = int(state.get("grenade_mastery_xp", _grenade_mastery_xp))
	if active_room_mode == "competitive":
		_comp_money = int(state.get("money", _comp_money))
		_comp_owned = WEAPON_CATALOG.owned_from_mask(int(state.get("owned_mask", 0)))
		if is_instance_valid(arsenal_panel) and arsenal_panel.visible and not _arsenal_choice.is_empty():
			_preview_arsenal_weapon(_arsenal_choice)
	if is_instance_valid(money_label):
		money_label.visible = active_room_mode == "competitive"
		money_label.text = COMPETITIVE_HUD.money_text(_comp_money)
	_update_player_match_stats(local_player_name, state)
	_update_combat_feedback(state)
	player.apply_server_stamina(float(state.get("stamina", player.stamina)), bool(state.get("exhausted", player.stamina_model.exhausted)))
	player.apply_server_health(float(state.get("health", player.health)))
	player.set_combat_dead(bool(state.get("dead", false)))
	player.respawn_left = float(state.get("respawn_left", 0.0))
	player.set_swimming(bool(state.get("is_swimming", false)))
	player.apply_server_slide(bool(state.get("sliding", false)))
	if is_instance_valid(team_label):
		# Free-for-all has no team to show.
		var team := str(state.get("team_id", ""))
		team_label.text = team.to_upper() if team in ["red", "blue"] else ""
		team_label.add_theme_color_override("font_color", UI_THEME.team_color(team) if team in ["red", "blue"] else UI_THEME.MUTED)
	if is_instance_valid(progression):
		progression.sync_server_total_xp(int(state.get("xp", progression.total_xp)))
	_update_hud()

func _on_network_room_state(state: Dictionary) -> void:
	if state.has("map_index"):
		var room_map := ARENA_LAYOUT.sanitize_map(int(state.get("map_index", active_map_index)))
		if room_map != active_map_index:
			# The server decides the map of the room; the client builds the same one.
			active_map_index = room_map
			_rebuild_arena()
			if is_instance_valid(player):
				player.swim_map_index = active_map_index
			# While loading, the loading screen already names the map.
			if not _is_loading:
				_show_meme_toast("MAP: %s" % _map_name())
	if state.has("match"):
		_apply_comp_state(state["match"])
	elif state.has("mode") and str(state.get("mode", "")) != "competitive" and not _comp.is_empty():
		# Moved to a room of another mode: the competitive locks end with the match.
		_comp = {}
		_comp_phase = ""
		_comp_owned.clear()
		if is_instance_valid(player):
			player.movement_locked = false
			player.combat_locked = false
	if state.is_empty() or state.has("members"):
		_apply_prematch(state)
		_apply_movement_locks()
	_update_objective_core(state)
	var meme_state: Dictionary = state.get("meme", {})
	_sync_sunshine(meme_state)
	_sync_stampede(meme_state)
	if state.has("phase"):
		_on_round_phase_state(state)
	if state.has("event_id"):
		var next_event := str(state.get("event_id", ""))
		if next_event != active_event:
			active_event = next_event
			_on_server_event_changed(active_event)
		event_left = float(state.get("event_left", 0.0))
		round_left = float(state.get("round_left", ROUND_SECONDS))
		_active_bomb_fuse = float(state.get("bomb_fuse", 0.0)) if bool(state.get("bomb_planted", false)) else -1.0
		if is_instance_valid(sfx):
			sfx.set_round_left(round_left)
		active_room_mode = str(state.get("mode", active_room_mode))
		hill_control = float(state.get("hill_control", hill_control))
		hill_points_red = float(state.get("hill_points_red", hill_points_red))
		hill_points_blue = float(state.get("hill_points_blue", hill_points_blue))
		if active_room_mode == "demolition" or active_room_mode == "competitive":
			var planted := bool(state.get("bomb_planted", false))
			var result := str(state.get("objective_result", ""))
			if is_instance_valid(sfx):
				sfx.set_bomb_fuse(float(state.get("bomb_fuse", 0.0)) if planted else -1.0)
			if result != _last_objective_result and result == "CORE DETONATED":
				var blast_site := str(state.get("bomb_site", "A"))
				COMBAT_FX_SCRIPT.grenade_explosion(self, MAP_WORLD_SCRIPT.objective_site(active_map_index, blast_site) + Vector3.UP * 0.5)
			_last_objective_result = result
			_objective = {"planted": planted, "site": str(state.get("bomb_site", "")), "fuse": float(state.get("bomb_fuse", 0.0)),
				"action": str(state.get("objective_action", "")), "progress": float(state.get("objective_progress", 0.0)), "result": result,
				"carrier": int((state.get("bomb_carry", {}) as Dictionary).get("carrier", 0)), "dropped": bool((state.get("bomb_carry", {}) as Dictionary).get("dropped", false)),
				"drop_position": (state.get("bomb_carry", {}) as Dictionary).get("position", Vector3.ZERO)}
			if active_room_mode == "competitive":
				_comp_phase_left = round_left
		else:
			_objective = {}
		_refresh_objective()
		var comp_round_over: bool = active_room_mode != "competitive" or _comp_phase == COMPETITIVE_HUD.PHASE_MATCH_END
		if round_left <= 0.0 and not _round_finished and comp_round_over and Time.get_ticks_msec() >= _ignore_round_end_until_ms:
			_finish_round()
	if state.has("members"):
		var members: Array = state.get("members", [])
		var names: Array[String] = []
		for member in members:
			names.append(str(member.get("display_name", "Player")) + ("" if bool(member.get("online", false)) else " (offline)"))
		if is_instance_valid(room_status_label):
			room_status_label.text = "ROOM %s • %s • %d/%d • %s" % [
				str(state.get("code", "")), str(state.get("mode", "ffa")).to_upper(), members.size(), int(state.get("max_players", 8)),
				", ".join(names)
			]
	_update_hud()

## Takes the match dictionary of a reliable room state: remembers it, announces phase changes and applies
## the local locks (no walking in freeze time, no shooting outside live rounds; the server enforces both).
func _apply_comp_state(match_state: Dictionary) -> void:
	var previous_phase := _comp_phase
	_comp = match_state
	_comp_phase = str(match_state.get("phase", ""))
	active_room_mode = "competitive"
	_comp_phase_left = float(match_state.get("phase_left", 0.0))
	var toast: String = COMPETITIVE_HUD.transition_toast(previous_phase, match_state)
	if not toast.is_empty() and not previous_phase.is_empty():
		# The line under the clock already says buy time, the round winner, half-time and warm-up in words
		# (COMPETITIVE_HUD.header), so only "GO!" is added as a notice.
		if _comp_phase == COMPETITIVE_HUD.PHASE_LIVE:
			_notice(toast, NOTICE_CENTER.IMPORTANT)
		if is_instance_valid(_town):
			_town.phase_change()
	var cue: String = COMPETITIVE_HUD.transition_cue(previous_phase, match_state, _local_team_id)
	if not cue.is_empty() and is_instance_valid(sfx):
		sfx.play(cue)
	if is_instance_valid(player):
		player.movement_locked = COMPETITIVE_HUD.movement_locked(_comp_phase)
		player.combat_locked = COMPETITIVE_HUD.combat_locked(_comp_phase)
	_refresh_objective()


## The one line under the clock in objective modes, short: what is happening to the bomb, otherwise what
## the local player's side has to do. Competitive rounds put the round and the score in front of it.
func _refresh_objective() -> void:
	if not is_instance_valid(objective_label):
		return
	var text := ""
	if active_room_mode == "king_of_the_hill":
		var hill_owner := "RED" if hill_control >= 100.0 else ("BLUE" if hill_control <= -100.0 else ("CONTESTED" if absf(hill_control) > 0.1 else "NEUTRAL"))
		var capture := "  •  %d%%" % int(absf(hill_control)) if hill_owner == "CONTESTED" else ""
		text = "HILL %s%s  •  RED %d / BLUE %d" % [hill_owner, capture, int(hill_points_red), int(hill_points_blue)]
	elif active_room_mode == "demolition" or active_room_mode == "competitive":
		text = _bomb_line()
		if active_room_mode == "competitive" and not _comp.is_empty():
			text = COMPETITIVE_HUD.header(_comp, _comp_phase_left, text)
	objective_label.text = text
	objective_label.visible = not text.is_empty()
	# A long line gets a smaller type before it gets a second line.
	var fit := UI_THEME.SIZE_M
	var font := objective_label.get_theme_font("font")
	while fit > 14 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x > objective_label.size.x:
		fit -= 1
	objective_label.add_theme_font_size_override("font_size", fit)


func _bomb_line() -> String:
	var result := str(_objective.get("result", ""))
	var action := str(_objective.get("action", ""))
	var percent := int(float(_objective.get("progress", 0.0)) / 3.0 * 100.0)
	var prompt := "  •  PRESS F" if _can_use_objective() and not UI_PLATFORM.is_touch() else ""
	if bool(_objective.get("planted", false)):
		var planted := "CORE AT %s  •  %d SEC" % [str(_objective.get("site", "")), int(ceil(float(_objective.get("fuse", 0.0))))]
		if action == "defuse":
			return planted + "  •  DEFUSING %d%%" % percent
		return planted + prompt
	if action.begins_with("plant"):
		return "PLANTING AT %s  %d%%" % [action.get_slice("_", 1).to_upper(), percent]
	# A finished round keeps its outcome on screen until the next one starts.
	if result in ["CORE DETONATED", "ENERGY CORE DEFUSED", "ATTACKERS ELIMINATED", "DEFENDERS ELIMINATED", "DEFENDERS SURVIVED", "TIME EXPIRED • DEFENDERS HOLD"]:
		return result
	match _local_team_id:
		"red":
			if _local_carries_core():
				return "YOU CARRY THE CORE  •  PLANT AT A OR B" + prompt + ("" if UI_PLATFORM.is_touch() else "  •  H DROPS")
			if bool(_objective.get("dropped", false)):
				return "CORE DROPPED  •  PICK IT UP" + prompt
			return "ESCORT THE CORE CARRIER" if int(_objective.get("carrier", 0)) > 0 else "PLANT AT A OR B"
		"blue":
			return "DEFEND A AND B"
	return ""


## Whether pressing plant / defuse would do something here and now (the server has the final word).
func _can_use_objective() -> bool:
	if not (active_room_mode == "demolition" or active_room_mode == "competitive") or _objective.is_empty():
		return false
	if not is_instance_valid(player) or player.is_dead:
		return false
	if active_room_mode == "competitive" and _comp_phase != COMPETITIVE_HUD.PHASE_LIVE:
		return false
	var at: Vector3 = player.global_position
	var above := Vector3(0.0, 1.5, 0.0)
	if bool(_objective.get("planted", false)):
		var site: Vector3 = MAP_WORLD_SCRIPT.objective_site(active_map_index, str(_objective.get("site", "A"))) + above
		return _local_team_id == "blue" and at.distance_to(site) <= OBJECTIVE_REACH
	if _local_team_id != "red":
		return false
	if bool(_objective.get("dropped", false)):
		return at.distance_to(_objective.get("drop_position", Vector3.ZERO)) <= CORE_PICKUP_REACH
	if not _local_carries_core():
		return false
	for site_name in ["A", "B"]:
		if at.distance_to(MAP_WORLD_SCRIPT.objective_site(active_map_index, site_name) + above) <= OBJECTIVE_REACH:
			return true
	return false


## True while the server says this player carries the Energy Core (the server decides; this only mirrors it).
func _local_carries_core() -> bool:
	var carrier := int(_objective.get("carrier", 0))
	return is_instance_valid(network) and network.is_authenticated and carrier > 0 and carrier == _local_peer_id()


## This client's peer id; `_local_peer_override` is a hook so HUD tests can play a peer without a connection.
func _local_peer_id() -> int:
	if _local_peer_override > 0:
		return _local_peer_override
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0


## H and the phone's Drop button: ask the server to put the core down.
func _request_core_drop() -> void:
	if _local_carries_core():
		network.request_objective_drop()


## F and the phone's Use button: ask the server to plant, defuse or pick the core up.
func _request_objective() -> void:
	if is_instance_valid(network) and network.is_authenticated:
		network.request_objective_interact()


## A dropped Energy Core lies on the floor as a glowing orb with a tall beam so attackers can find it. Two meshes,
## only while the server says it is dropped; its place comes from the snapshot, never from the client.
func _update_dropped_core(state: Dictionary) -> void:
	var carry: Dictionary = state.get("bomb_carry", {})
	var dropped := bool(carry.get("dropped", false)) and str(state.get("mode", "")) in ["demolition", "competitive"]
	if not dropped:
		if is_instance_valid(_dropped_core_marker):
			_dropped_core_marker.queue_free()
		_dropped_core_marker = null
		return
	var at: Vector3 = carry.get("position", Vector3.ZERO)
	if not is_instance_valid(_dropped_core_marker):
		_dropped_core_marker = Node3D.new()
		_dropped_core_marker.name = "DroppedCore"
		var glow := StandardMaterial3D.new()
		glow.albedo_color = UI_THEME.WARM
		glow.emission_enabled = true
		glow.emission = UI_THEME.WARM
		glow.emission_energy_multiplier = 2.0
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var orb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.24
		sphere.height = 0.48
		sphere.radial_segments = 12
		sphere.rings = 6
		orb.mesh = sphere
		orb.material_override = glow
		orb.position.y = 0.35
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dropped_core_marker.add_child(orb)
		var beam_material := StandardMaterial3D.new()
		beam_material.albedo_color = Color(UI_THEME.WARM, 0.28)
		beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		var beam := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.07
		tube.bottom_radius = 0.07
		tube.height = 9.0
		tube.radial_segments = 6
		tube.rings = 1
		tube.cap_top = false
		tube.cap_bottom = false
		beam.mesh = tube
		beam.material_override = beam_material
		beam.position.y = 4.5
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dropped_core_marker.add_child(beam)
		add_child(_dropped_core_marker)
	_dropped_core_marker.global_position = at


func _update_objective_core(state: Dictionary) -> void:
	_update_dropped_core(state)
	# The Energy Core's look comes only from the room snapshot (planting, armed, defusing, defused); see
	# scripts/objective/energy_core_visual.gd. Phones get no dynamic light, only the glow quad and ground ring.
	var phase: String = ENERGY_CORE_VISUAL.phase_of(state) if str(state.get("mode", "")) in ["demolition", "competitive"] else ENERGY_CORE_VISUAL.PHASE_HIDDEN
	var site: String = ENERGY_CORE_VISUAL.site_of(state)
	if phase == ENERGY_CORE_VISUAL.PHASE_HIDDEN or site.is_empty():
		if is_instance_valid(_objective_core_visual):
			_objective_core_visual.queue_free()
		_objective_core_visual = null
		_objective_core_site = ""
		return
	if not is_instance_valid(_objective_core_visual) or _objective_core_site != site:
		if is_instance_valid(_objective_core_visual):
			_objective_core_visual.queue_free()
		_objective_core_site = site
		_objective_core_visual = ENERGY_CORE_VISUAL.new()
		_objective_core_visual.setup(site, not UI_PLATFORM.is_touch())
		_objective_core_visual.position = ARENA_LAYOUT.objective_site(active_map_index, site) + ENERGY_CORE_VISUAL.GROUND_OFFSET
		add_child(_objective_core_visual)
	_objective_core_visual.apply_state(state)

func _sync_sunshine(state: Dictionary) -> void:
	# The meme dictionary is shared by several events; only the sunshine one carries an impact flag.
	if state.is_empty() or not state.has("impact"):
		if is_instance_valid(_sunshine_fx):
			_sunshine_fx.queue_free()
			_sunshine_fx = null
		_sunshine_hit = false
		return
	if not is_instance_valid(_sunshine_fx):
		_sunshine_fx = SUNSHINE_FX.new()
		add_child(_sunshine_fx)
	_sunshine_fx.sync_state(state)
	if bool(state.impact) and not _sunshine_hit:
		_sunshine_hit = true
		if int(state.target) == multiplayer.get_unique_id():
			_show_meme_toast("YOU GOT HAMMERED BY LEBRON JAMES")
			if is_instance_valid(crosshair):
				crosshair.flash_damage(100.0)


## The OX STAMPEDE picture follows the meme dictionary of the snapshot ({"kind": "stampede", ...}); no dictionary (or
## another event's) removes it.
func _sync_stampede(state: Dictionary) -> void:
	if str(state.get("kind", "")) != "stampede":
		if is_instance_valid(_stampede_fx):
			_stampede_fx.queue_free()
			_stampede_fx = null
		return
	if not is_instance_valid(_stampede_fx):
		_stampede_fx = STAMPEDE_FX.new()
		add_child(_stampede_fx)
	_stampede_fx.sync_state(state)


func _on_server_event_changed(event_id: String) -> void:
	if is_instance_valid(event_fx):
		event_fx.set_event(event_id)
	if is_instance_valid(player):
		player.apply_event(event_id)
	for remote in remote_players.values():
		if is_instance_valid(remote):
			remote.set_big_head(event_id == "BIG_HEAD")
	if event_id == "REVERSE_PANIC":
		_notice("REVERSE CONTROLS PANIC • MOVEMENT REVERSED", NOTICE_CENTER.CRITICAL)
	elif event_id == "SUNSHINE":
		_show_meme_toast("LEBRON JAMES: YOU ARE MY SUNSHINE")
	elif event_id == "OX_STAMPEDE":
		_notice("OX STAMPEDE • CLEAR THE MARKED AVENUE", NOTICE_CENTER.CRITICAL)
	if event_id.is_empty():
		RenderingServer.set_default_clear_color(Color(0.015, 0.025, 0.055))
		return
	if event_id == "PINK_SKY":
		RenderingServer.set_default_clear_color(Color(0.20, 0.045, 0.18))
	if event_id == "DUCK_PARADE" or event_id == "DUCK_EXE":
		_spawn_duck_mascot()
	if event_id == "METEOR_SHOWER":
		_spawn_meteor_shower()
	var messages := {
		"METEOR_SHOWER": "LOOK UP! DECORATIVE METEORS",
		"ICE_WORLD": "ICE WORLD: SERVER-SIMULATED SLIPPERY MOVEMENT",
		"DOUBLE_XP": "DOUBLE XP IS ACTIVE",
		"BONK_MODE": "BONK MODE: SERVER SPEED BOOST",
		"NPC_MODE": "NPC MODE: MOVEMENT MODIFIER",
		"CONFETTI_STORM": "CONFETTI STORM!",
		"DUCK_PARADE": "DUCK PARADE!",
		"DUCK_EXE": "DUCK.EXE HAS STOPPED RESPONDING",
		"FREEZE_FRAME": "FREEZE FRAME: ALL MOVEMENT PAUSED"
	}
	if messages.has(event_id):
		# A frozen screen needs explaining at once; the rest is flavour.
		_notice(str(messages[event_id]), NOTICE_CENTER.CRITICAL if event_id == "FREEZE_FRAME" else NOTICE_CENTER.INFO)

func _on_room_invite_received(owner_name: String, room_code: String) -> void:
	if is_instance_valid(room_status_label):
		room_status_label.text = "%s invited you • room %s" % [owner_name, room_code]
	if is_instance_valid(room_code_input):
		room_code_input.text = room_code

func _on_network_connect_pressed() -> void:
	if not is_instance_valid(network) or not is_instance_valid(network_host_input):
		return
	var host := network_host_input.text.strip_edges()
	if host.is_empty():
		_on_network_status_changed("Enter a deployed server host")
		return
	if not _is_signed_in():
		network.connect_as_guest(host, local_player_name)
		return
	network.connect_to_server(host, str(backend.access_token))

func _on_create_room_pressed() -> void:
	if is_instance_valid(network):
		network.request_create_room(true, selected_game_mode, selected_map_index)

func _on_quick_match_pressed() -> void:
	if is_instance_valid(network):
		network.request_quick_match(selected_game_mode, selected_map_index)

func _on_join_room_pressed() -> void:
	if is_instance_valid(network) and is_instance_valid(room_code_input):
		network.request_join_room(room_code_input.text)

func _on_invite_friend_pressed() -> void:
	if not is_instance_valid(network) or not network.is_authenticated or not is_instance_valid(backend) or not is_instance_valid(friend_name_input):
		return
	var target_name := friend_name_input.text.strip_edges().to_lower()
	if target_name.is_empty():
		return
	var friends: Dictionary = await backend.get_friends()
	if not friends.get("ok", false):
		if is_instance_valid(room_status_label):
			room_status_label.text = "Could not load friends"
		return
	for friend in friends.get("data", []):
		if str(friend.get("username", "")).to_lower() == target_name:
			network.request_invite_friend(str(friend.get("id", "")))
			if is_instance_valid(room_status_label):
				room_status_label.text = "Invite sent to " + str(friend.get("username", "friend"))
			return
	if is_instance_valid(room_status_label):
		room_status_label.text = "Friend username not found"

func _on_remote_player_state(peer_id: int, state: Dictionary) -> void:
	_remote_states[peer_id] = state
	var remote_name := str(state.get("display_name", "Player"))
	_update_player_match_stats(remote_name, state, peer_id)
	var remote = remote_players.get(peer_id)
	if not is_instance_valid(remote):
		remote = REMOTE_PLAYER_SCRIPT.new()
		remote.name = "RemotePlayer_%d" % peer_id
		add_child(remote)
		remote_players[peer_id] = remote
	remote.set_player_identity(
		remote_name,
		Color.from_string(str(state.get("color", "#27D7E7")), Color("#27D7E7")),
		str(state.get("outfit_id", "outfit_default")),
		state.get("accessory_id")
	)
	remote.set_big_head(active_event == "BIG_HEAD")
	remote.sync_weapon(str(state.get("equipped_weapon_id", WEAPON_CATALOG.DEFAULT_ID)), bool(state.get("grounded", true)), str(state.get("skin_id", "")))
	remote.set_aim_pitch(float(state.get("pitch", 0.0)))
	remote.sync_reload(float(state.get("reload_left", 0.0)))
	remote.apply_network_state(state.get("position", Vector3.ZERO), float(state.get("yaw", 0.0)), bool(state.get("sliding", false)), float(state.get("health", 100.0)), bool(state.get("dead", false)), str(state.get("team_id", "")), str(state.get("emote_id", "")), bool(state.get("is_swimming", false)))
	remote.set_result_pose(str(state.get("match_outcome", "")) if _round_finished else "")



func _on_blaster_fx_received(shooter_peer_id: int, origin: Vector3, endpoint: Vector3, weapon_id: String) -> void:
	var remote = remote_players.get(shooter_peer_id)
	if is_instance_valid(remote):
		remote.play_weapon_fire(weapon_id)
	# Other players are heard in the simplified "far" layering, a different variant each shot. The shot
	# is heard through doors and around corners, and muffled behind walls (see sound_paths.gd).
	var own_body: Array[RID] = []
	var ears := origin
	if is_instance_valid(player) and player.is_inside_tree():
		own_body.append(player.get_rid())
		ears = player.global_position + Vector3.UP * 1.5
	WORLD_AUDIO.play_at(self, WEAPON_AUDIO.stream(weapon_id, WEAPON_AUDIO.FAR, randi() % WEAPON_AUDIO.VARIANTS), origin, -7.0, 42.0, 9.0, ears, own_body, 1.0, "RemoteWeaponAudio", AUDIO_BUSES.WEAPONS)
	var beam_color: Color = PLAYER_SCRIPT.WEAPON_STATS.get(weapon_id, {}).get("color", Color("#FFE7A3"))
	_spawn_tracer(origin, endpoint, beam_color)
	if origin.distance_to(endpoint) < 64.0:
		COMBAT_FX_SCRIPT.hit_impact(self, endpoint, weapon_id, beam_color, _impact_power(weapon_id))


## The pellets of a shotgun blast (the first one arrives with _on_blaster_fx_received).
func _on_pellet_fx_received(_shooter_peer_id: int, origin: Vector3, endpoints: PackedVector3Array, weapon_id: String) -> void:
	var beam_color: Color = PLAYER_SCRIPT.WEAPON_STATS.get(weapon_id, {}).get("color", Color("#FFE7A3"))
	for index in range(1, endpoints.size()):
		_spawn_tracer(origin, endpoints[index], beam_color)
		if origin.distance_to(endpoints[index]) < 40.0 and index % 2 == 0:
			COMBAT_FX_SCRIPT.hit_impact(self, endpoints[index], weapon_id, beam_color, _impact_power(weapon_id))


## Bullet size for impact effects: pellets are small, long-range rounds are bigger.
func _impact_power(weapon_id: String) -> float:
	var entry: Dictionary = WEAPON_CATALOG.data(weapon_id)
	if int(entry.pellets) > 1:
		return 0.55
	return clampf(float(entry.damage) / 30.0, 0.7, 1.6)


## A thin, short-lived tracer line from the muzzle to where the shot ended.
func _spawn_tracer(origin: Vector3, endpoint: Vector3, color: Color) -> void:
	var beam := MeshInstance3D.new()
	beam.name = "RemoteBulletTracer"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.012, 0.012, 1.0)
	beam.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, 0.85)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.0
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.material_override = material
	add_child(beam)
	beam.global_position = (origin + endpoint) * 0.5
	var up := Vector3.RIGHT if absf((endpoint - origin).normalized().dot(Vector3.UP)) > 0.97 else Vector3.UP
	beam.look_at(endpoint, up)
	beam.scale.z = maxf(0.05, origin.distance_to(endpoint))
	get_tree().create_timer(0.07).timeout.connect(beam.queue_free)

func _on_grenade_spawn_received(grenade_id: int, origin: Vector3, launch_velocity: Vector3) -> void:
	var grenade := MeshInstance3D.new()
	grenade.name = "NetworkGrenade_%d" % grenade_id
	var mesh := SphereMesh.new()
	mesh.radius = 0.16
	mesh.height = 0.32
	grenade.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#E7A83E")
	material.metallic = 0.55
	material.roughness = 0.35
	grenade.material_override = material
	add_child(grenade)
	grenade.global_position = origin
	_client_grenade_visuals[grenade_id] = {"node": grenade, "velocity": launch_velocity}

func _on_grenade_exploded_received(grenade_id: int, position_value: Vector3) -> void:
	var entry: Dictionary = _client_grenade_visuals.get(grenade_id, {})
	var grenade: Node = entry.get("node")
	if is_instance_valid(grenade):
		grenade.queue_free()
	_client_grenade_visuals.erase(grenade_id)
	COMBAT_FX_SCRIPT.grenade_explosion(self, position_value)

func _update_player_match_stats(player_name: String, state: Dictionary, peer_id: int = LOCAL_MATCH_PLAYER) -> void:
	match_stats[peer_id] = {
		"name": player_name, "is_local": peer_id == LOCAL_MATCH_PLAYER, "peer_id": peer_id,
		"kills": int(state.get("kills", 0)), "deaths": int(state.get("deaths", 0)),
		"score": int(state.get("score", 0)), "team_id": str(state.get("team_id", "")),
		"ping": int(state.get("ping", 0)) if peer_id != LOCAL_MATCH_PLAYER else (int(network.round_trip_ms()) if is_instance_valid(network) else 0),
		"shots_fired": int(state.get("shots_fired", 0)), "shots_hit": int(state.get("shots_hit", 0)),
		"damage_dealt": float(state.get("damage_dealt", 0.0)),
		"damage_received": float(state.get("damage_received", 0.0)),
		"match_xp": maxi(0, int(state.get("match_xp", 0)))
	}
	_queue_scoreboard_refresh()

func _queue_scoreboard_refresh() -> void:
	# A snapshot updates several players in one frame. Rebuild the visible table once.
	if is_instance_valid(scoreboard_panel) and scoreboard_panel.visible and not _scoreboard_refresh_queued:
		_scoreboard_refresh_queued = true
		_flush_scoreboard_refresh.call_deferred()

var _scoreboard_refresh_queued := false

func _flush_scoreboard_refresh() -> void:
	_scoreboard_refresh_queued = false
	if is_instance_valid(scoreboard_panel) and scoreboard_panel.visible:
		_refresh_scoreboard()

func _refresh_scoreboard() -> void:
	if not is_instance_valid(scoreboard_rows):
		return
	var entries: Array[Dictionary] = []
	for stats in match_stats.values():
		entries.append(stats)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.kills) == int(b.kills):
			return int(a.score) > int(b.score)
		return int(a.kills) > int(b.kills)
	)
	var local_stats: Dictionary = match_stats.get(LOCAL_MATCH_PLAYER, {})
	if is_instance_valid(scoreboard_local_stats):
		# Level and weapon mastery live here rather than on the fighting screen.
		var career: Array[String] = []
		if is_instance_valid(progression):
			career.append("LEVEL %d  (%d / %d XP)" % [progression.level, progression.xp, progression.xp_for_next_level()])
		career.append("FIREARMS %s  •  GRENADE %s" % [_weapon_mastery_rank(_blaster_mastery_xp), _weapon_mastery_rank(_grenade_mastery_xp)])
		scoreboard_local_stats.text = "YOU  •  K %d   D %d   SCORE %d\n%s" % [int(local_stats.get("kills", 0)), int(local_stats.get("deaths", 0)), int(local_stats.get("score", 0)), "  •  ".join(career)]
	var can_report: bool = is_instance_valid(network) and network.is_authenticated
	SCOREBOARD_PANEL.fill(scoreboard_rows, entries, local_player_name, _on_report_flag_pressed if can_report else Callable())

## The phone button and the menu toggle the board; it stays open until toggled again.
func _toggle_scoreboard() -> void:
	if not is_instance_valid(scoreboard_panel):
		return
	if scoreboard_panel.visible:
		_hide_scoreboard()
	else:
		_show_scoreboard(true)


func _show_scoreboard(pinned: bool) -> void:
	if not is_instance_valid(scoreboard_panel):
		return
	scoreboard_panel.visible = true
	_scoreboard_pinned = pinned
	_refresh_scoreboard()
	_update_scoreboard_hint()
	if pinned and not _touch_device():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _hide_scoreboard() -> void:
	_scoreboard_pinned = false
	_close_report_picker()
	if is_instance_valid(scoreboard_panel):
		scoreboard_panel.visible = false
	_restore_mouse_capture()


func _touch_device() -> bool:
	return OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()


## Gives the mouse back to the game, unless another panel still needs the cursor.
func _restore_mouse_capture() -> void:
	if _touch_device() or _scoreboard_pinned:
		return
	var other_panel_open := _is_pause_open() \
		or (is_instance_valid(lobby_panel) and lobby_panel.visible) \
		or (is_instance_valid(arsenal_panel) and arsenal_panel.visible) \
		or (is_instance_valid(admin_panel) and admin_panel.visible)
	if not other_panel_open and not _round_finished:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_scoreboard_hint() -> void:
	if not is_instance_valid(scoreboard_hint):
		return
	if _touch_device():
		scoreboard_hint.text = "Tap REPORT next to a player to report them"
	elif _scoreboard_pinned:
		scoreboard_hint.text = "TAB to close  •  click REPORT to report a player"
	else:
		scoreboard_hint.text = "Hold TAB to peek  •  tap TAB to keep it open and report players"


## Hold Tab to peek (shown while held). A quick tap pins the board open with the cursor free, so a
## player can be reported; Tab again closes it.
func _on_tab_event(pressed: bool) -> void:
	if pressed:
		if is_instance_valid(scoreboard_panel) and scoreboard_panel.visible and _scoreboard_pinned:
			_hide_scoreboard()
			return
		_tab_down_ms = Time.get_ticks_msec()
		_show_scoreboard(false)
		return
	if not is_instance_valid(scoreboard_panel) or not scoreboard_panel.visible or _scoreboard_pinned:
		return
	if Time.get_ticks_msec() - _tab_down_ms >= TAB_PEEK_MS:
		_hide_scoreboard()
	else:
		_show_scoreboard(true)


func _on_report_flag_pressed(peer_id: int, player_name: String, _button: Control) -> void:
	_open_report_picker(peer_id, player_name)


func _build_report_picker(root: Control) -> void:
	report_picker = GAME_HUD.plate(root, "ReportPicker", 0.5, 0.5, -170.0, -150.0, 340.0, 300.0, UI_THEME.DANGER)
	report_picker.z_index = 30
	report_picker.visible = false
	var column := VBoxContainer.new()
	column.name = "ReasonList"
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 16.0
	column.offset_right = -16.0
	column.offset_top = 12.0
	column.offset_bottom = -12.0
	column.add_theme_constant_override("separation", 6)
	report_picker.add_child(column)
	var title := GAME_HUD.label(column, "REPORT PLAYER", UI_THEME.SIZE_L, UI_THEME.INK, "bold")
	title.name = "ReportTitle"
	for reason in PLAYER_REPORTS.reason_ids():
		var choice := Button.new()
		choice.name = "Reason_" + reason
		choice.text = PLAYER_REPORTS.reason_label(reason).to_upper()
		choice.focus_mode = Control.FOCUS_NONE
		choice.custom_minimum_size = Vector2(0.0, maxf(36.0, _ui_root.touch_target * 0.8) if is_instance_valid(_ui_root) else 36.0)
		choice.pressed.connect(_submit_report.bind(reason))
		column.add_child(choice)
	var cancel := Button.new()
	cancel.name = "ReportCancel"
	cancel.text = "CANCEL"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(_close_report_picker)
	column.add_child(cancel)


func _open_report_picker(peer_id: int, player_name: String) -> void:
	if not is_instance_valid(report_picker):
		return
	_report_target_peer = peer_id
	var title: Label = report_picker.find_child("ReportTitle", true, false)
	if is_instance_valid(title):
		title.text = "REPORT  " + player_name.to_upper()
	report_picker.visible = true


func _close_report_picker() -> void:
	_report_target_peer = 0
	if is_instance_valid(report_picker):
		report_picker.visible = false


func _submit_report(reason: String) -> void:
	var target := _report_target_peer
	_close_report_picker()
	if target > 0 and is_instance_valid(network):
		network.request_report_player(target, reason)


func _on_report_result(ok: bool, message: String) -> void:
	_show_meme_toast(("REPORT SENT • " if ok else "REPORT NOT SENT • ") + message)


## Right after dying: the camera follows the killer's eyes (kill cam), then teammates can be cycled.
func _begin_killcam(state: Dictionary) -> void:
	if not is_instance_valid(spectate) or not is_instance_valid(player):
		return
	var killer := int(state.get("killer_peer", 0))
	var killer_state: Dictionary = _remote_states.get(killer, {})
	var metres := 0.0
	if not killer_state.is_empty():
		metres = (killer_state.get("position", Vector3.ZERO) as Vector3).distance_to(player.global_position)
	spectate.begin(killer, str(killer_state.get("display_name", "")), str(state.get("killer_weapon", "")).to_upper(), metres, player.view_camera(), str(state.get("team_id", "")))

func _on_kill_feed_received(killer_name: String, victim_name: String, weapon_name: String) -> void:
	if not is_instance_valid(kill_feed_container):
		return
	if is_instance_valid(_town):
		_town.kill(_team_of_name(killer_name))
	var entry := KILL_FEED_ENTRY.build(killer_name, victim_name, _kill_feed_icon(weapon_name), local_player_name)
	kill_feed_container.add_child(entry)
	# queue_free() keeps the child in the tree until the end of the frame, so the
	# loop must detach it first or the child count never drops and it never ends.
	var keep_rows := GAME_HUD.TOUCH_KILL_FEED_ROWS if is_instance_valid(_ui_root) and _ui_root.is_touch else 5
	while kill_feed_container.get_child_count() > keep_rows:
		var oldest: Node = kill_feed_container.get_child(0)
		kill_feed_container.remove_child(oldest)
		oldest.queue_free()
	# Bind the tween to the entry so it is cancelled if the entry is freed early.
	var fade := entry.create_tween()
	fade.tween_interval(5.0)
	fade.tween_property(entry, "modulate:a", 0.0, 0.45)
	fade.tween_callback(entry.queue_free)

## The kill feed carries the weapon's display name ("ASSAULT RIFLE") or "GRENADE"; this finds its icon.
func _kill_feed_icon(weapon_name: String) -> String:
	if weapon_name.to_upper() == "GRENADE":
		return "grenade"
	for weapon_id: String in WEAPON_ORDER:
		if WEAPON_CATALOG.display_name(weapon_id).to_upper() == weapon_name.to_upper():
			return UI_ICONS.weapon_name(weapon_id)
	return "kill"

func _weapon_mastery_rank(xp_value: int) -> String:
	if xp_value >= 600:
		return "GOLD"
	if xp_value >= 300:
		return "SILVER"
	if xp_value >= 100:
		return "BRONZE"
	return "LEVEL 0"

## The team a player belongs to ("red", "blue", or "" in free-for-all and for non-players like the herd).
func _team_of_name(player_name: String) -> String:
	for stats in match_stats.values():
		if str(stats.get("name", "")) == player_name:
			var team := str(stats.get("team_id", ""))
			return team if team in ["red", "blue"] else ""
	return ""

func _on_killstreak_received(player_name: String, streak: int, bonus: int) -> void:
	if is_instance_valid(_town):
		_town.streak(_team_of_name(player_name))
	var title := "DOMINATING" if streak >= 10 else ("UNSTOPPABLE" if streak >= 7 else ("RAMPAGE" if streak >= 5 else "KILL STREAK"))
	_notice("%s  •  %s x%d  •  +%d SCORE" % [player_name.to_upper(), title, streak, bonus], NOTICE_CENTER.IMPORTANT)

func _on_remote_player_left(peer_id: int) -> void:
	var remote: Node = remote_players.get(peer_id)
	if is_instance_valid(remote):
		remote.queue_free()
	remote_players.erase(peer_id)
	_remote_states.erase(peer_id)
	if _report_target_peer == peer_id:
		_close_report_picker()
	if match_stats.erase(peer_id):
		_queue_scoreboard_refresh()

func _process(delta: float) -> void:
	if is_instance_valid(_notices):
		_notices.held = _is_loading or _round_finished or (is_instance_valid(_match_start.count_label) and _match_start.count_label.visible)
	if _is_loading:
		return
	var menu_open: bool = _round_finished or _is_pause_open() or (is_instance_valid(lobby_panel) and lobby_panel.visible) or (is_instance_valid(arsenal_panel) and arsenal_panel.visible)
	if _match_start.update(Time.get_ticks_msec(), not menu_open) == "tick" and is_instance_valid(sfx):
		sfx.play("tick")
	if not _vote_panel.is_empty():
		_vote_refresh_accum += delta
		if _vote_refresh_accum >= 0.25:
			_vote_refresh_accum = 0.0
			_refresh_vote_panel()
	if is_instance_valid(crosshair) and is_instance_valid(player):
		crosshair.visible = not player.ui_blocked and not player.arsenal_open and not player.is_dead and not _round_finished
	if OS.get_cmdline_user_args().has("--server"):
		return
	_update_aim_assist()
	if is_instance_valid(_town):
		_town.set_countdown(-1.0 if _round_finished else round_left)
	for grenade_id in _client_grenade_visuals.keys():
		var entry: Dictionary = _client_grenade_visuals[grenade_id]
		var grenade_node: Node3D = entry.get("node")
		if not is_instance_valid(grenade_node):
			_client_grenade_visuals.erase(grenade_id)
			continue
		# Same bounce model as the server; only the world (layer 1) stops the visual.
		var stepped: Dictionary = GRENADE_PHYSICS.step(grenade_node.global_position, entry.get("velocity", Vector3.ZERO), delta, get_world_3d().direct_space_state, [], 1)
		grenade_node.global_position = stepped.position
		entry.velocity = stepped.velocity
		_client_grenade_visuals[grenade_id] = entry
	if _round_finished:
		return
	if is_instance_valid(graphics):
		graphics.update_performance(delta)
	if is_instance_valid(network) and network.is_authenticated:
		_update_hud()
		return
	round_left = maxf(0.0, round_left - delta)
	if round_left <= 0.0:
		_finish_round()
		_update_hud()
		return
	if active_event.is_empty():
		event_clock -= delta
		if event_clock <= 0.0:
			_start_random_event()
	else:
		event_left -= delta
		if event_left <= 0.0:
			_end_event()
	_update_hud()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_all_touch_actions()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Android back button: open/close the pause menu instead of quitting the game.
		_toggle_pause_menu()

func _unhandled_input(event: InputEvent) -> void:
	if _is_loading:
		return
	if event.is_action_pressed("match_ready") and not event.is_echo() and _match_start.active() and not _is_pause_open():
		_match_start.toggle_ready()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if is_instance_valid(lobby_panel) and lobby_panel.visible:
			_toggle_lobby()
		elif is_instance_valid(arsenal_panel) and arsenal_panel.visible:
			_toggle_arsenal()
		else:
			_toggle_pause_menu()
		get_viewport().set_input_as_handled()
		return
	if _is_pause_open():
		# Swallow gameplay keys while the pause menu is open.
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("weapon_next"):
		_cycle_weapon(1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("weapon_prev"):
		_cycle_weapon(-1)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# 1..9 pick the first nine weapons of the arsenal order, 0 the tenth.
		var slot: int = event.keycode - KEY_1 if event.keycode >= KEY_1 and event.keycode <= KEY_9 else (9 if event.keycode == KEY_0 else -1)
		if slot >= 0 and slot < WEAPON_ORDER.size():
			_select_weapon(WEAPON_ORDER[slot])
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		_inspect_current_weapon()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		_toggle_arsenal()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("throw_grenade") and is_instance_valid(network) and network.is_authenticated and is_instance_valid(player):
		_request_grenade()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("objective_interact") and is_instance_valid(network) and network.is_authenticated:
		_request_objective()
	if event.is_action_pressed("objective_drop"):
		_request_core_drop()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and not event.echo and event.keycode == KEY_TAB:
		_on_tab_event(event.pressed)
		get_viewport().set_input_as_handled()
		return
	if not admin_available or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F8:
		_toggle_admin_panel()
		get_viewport().set_input_as_handled()

func _cycle_weapon(direction: int) -> void:
	if not is_instance_valid(player):
		return
	var current_index := WEAPON_ORDER.find(player.selected_weapon_id)
	current_index = posmod(current_index + direction, WEAPON_ORDER.size())
	_select_weapon(WEAPON_ORDER[current_index])

func _select_weapon(weapon_id: String) -> void:
	if not WEAPON_ORDER.has(weapon_id) or not is_instance_valid(player):
		return
	if active_room_mode == "competitive" and not _comp_owned.has(weapon_id):
		# Not owned yet: during buy time the key buys it (the server checks money and phase), otherwise say why not.
		var action: Dictionary = COMPETITIVE_HUD.arsenal_action(weapon_id, false, false, _comp_money, _comp_phase in [COMPETITIVE_HUD.PHASE_FREEZE, COMPETITIVE_HUD.PHASE_WARMUP])
		if str(action.action) == "buy" and is_instance_valid(network):
			network.request_buy_weapon(weapon_id)
		else:
			_show_meme_toast("%s: %s" % [WEAPON_CATALOG.display_name(weapon_id), str(action.caption).to_upper()])
		return
	player.set_selected_weapon(weapon_id)
	if is_instance_valid(network) and network.is_authenticated:
		network.request_select_weapon(weapon_id)
	_refresh_weapon_card(weapon_id)
	if is_instance_valid(arsenal_panel) and arsenal_panel.visible:
		arsenal_panel.visible = false
		player.set_arsenal_open(false)
		if not OS.has_feature("mobile") and not DisplayServer.is_touchscreen_available():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _update_combat_feedback(state: Dictionary) -> void:
	_local_team_id = str(state.get("team_id", ""))
	if is_instance_valid(crosshair):
		crosshair.set_protected(float(state.get("spawn_protect_left", 0.0)) > 0.0)
	var hits := int(state.get("shots_hit", 0))
	var kills := int(state.get("kills", 0))
	var health_now := float(state.get("health", 100.0))
	if is_instance_valid(crosshair):
		if _prev_local_hits >= 0 and hits > _prev_local_hits:
			crosshair.flash_hit(kills > _prev_local_kills, int(state.get("headshots", 0)) > _prev_local_headshots)
			if is_instance_valid(sfx):
				sfx.play("kill" if kills > _prev_local_kills else "hit")
		if _prev_local_health >= 0.0 and health_now < _prev_local_health - 0.5 and not bool(state.get("dead", false)):
			crosshair.flash_damage(_prev_local_health - health_now)
			if is_instance_valid(sfx):
				sfx.play("damage")
	if is_instance_valid(sfx):
		sfx.set_low_health(health_now, not bool(state.get("dead", false)))
	var dead_now := bool(state.get("dead", false))
	if dead_now and not _prev_local_dead:
		_begin_killcam(state)
	elif _prev_local_dead and not dead_now and is_instance_valid(spectate):
		spectate.end()
	if _prev_local_dead and not dead_now and is_instance_valid(sfx):
		sfx.play_recorded("respawn", -8.0)
	_prev_local_dead = dead_now
	_prev_local_hits = hits
	_prev_local_kills = kills
	_prev_local_headshots = int(state.get("headshots", 0))
	_prev_local_health = health_now

func _is_pause_open() -> bool:
	return is_instance_valid(pause_menu) and pause_menu.visible

func _toggle_pause_menu() -> void:
	if not is_instance_valid(pause_menu) or not is_instance_valid(player) or _round_finished:
		return
	var opening: bool = not pause_menu.visible
	if opening:
		pause_menu.set_practice(is_instance_valid(_practice))
	pause_menu.visible = opening
	player.ui_blocked = opening
	if opening:
		_release_all_touch_actions()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not OS.has_feature("mobile") and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_leave_match_requested() -> void:
	if is_instance_valid(network):
		network.request_leave_room()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_release_all_touch_actions()
	# Reloading the scene closes the network peer (see OxenWarNetwork._exit_tree) and
	# returns to the main menu.
	get_tree().reload_current_scene()

func _on_sensitivity_changed(value: float) -> void:
	if is_instance_valid(player):
		player.look_sensitivity = value

## Fades the HUD (not the crosshair) to the player's opacity setting.
func _apply_hud_opacity() -> void:
	if not is_instance_valid(_ui_root):
		return
	var opacity: float = USER_SETTINGS.hud_opacity()
	for child in _ui_root.content.get_children():
		if child is CanvasItem and child != crosshair:
			child.modulate.a = opacity

## Touch aim assist: slow the view a little while the crosshair is near an enemy we can see.
func _update_aim_assist() -> void:
	if not is_instance_valid(player):
		return
	player.look_assist_scale = 1.0
	if _aim_assist_strength <= 0.0 or player.is_dead or player.ui_blocked:
		return
	var look: Dictionary = player.look_ray()
	if look.is_empty():
		return
	var origin: Vector3 = look.origin
	var direction: Vector3 = look.direction
	var best_angle := 999.0
	var best_point := Vector3.ZERO
	for remote in remote_players.values():
		if not is_instance_valid(remote) or remote.is_dead():
			continue
		if not _local_team_id.is_empty() and remote.team_id == _local_team_id:
			continue
		var point: Vector3 = remote.global_position + Vector3.UP * 1.2
		var to_enemy := point - origin
		if to_enemy.length() > LOOK_CONTROL.ASSIST_RANGE or to_enemy.length() < 0.5:
			continue
		var angle := rad_to_deg(direction.angle_to(to_enemy))
		if angle < best_angle:
			best_angle = angle
			best_point = point
	if best_angle >= LOOK_CONTROL.ASSIST_CONE_DEG:
		return
	# Walls hide enemies: no slowdown (and no tell) when something solid is in the way.
	var query := PhysicsRayQueryParameters3D.create(origin, best_point)
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	if not player.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return
	player.look_assist_scale = LOOK_CONTROL.assist_scale(best_angle, _aim_assist_strength)

func _refresh_aim_assist_setting() -> void:
	var touch: bool = is_instance_valid(_ui_root) and _ui_root.is_touch
	_aim_assist_strength = USER_SETTINGS.aim_assist() if touch else 0.0

func _on_input_settings_changed() -> void:
	_apply_hud_opacity()
	_refresh_aim_assist_setting()
	# The pause menu has already saved the value; the player re-reads all touch, gyro and ADS settings.
	if is_instance_valid(player):
		player.load_input_settings()

func _toggle_admin_panel() -> void:
	if not admin_available or not is_instance_valid(admin_panel):
		return
	admin_panel.visible = not admin_panel.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if admin_panel.visible else Input.MOUSE_MODE_CAPTURED

func _setup_input() -> void:
	preload("res://scripts/input_bindings.gd").ensure()

func _build_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	_arena_sky = sky_material
	sky_material.sky_top_color = Color(0.015, 0.025, 0.08)
	sky_material.sky_horizon_color = Color(0.18, 0.10, 0.25)
	sky_material.ground_bottom_color = Color("#111827")
	sky_material.ground_horizon_color = Color("#3B3550")
	sky_material.sun_angle_max = 28.0
	sky.sky_material = sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.56, 0.82)
	env.ambient_light_energy = 0.7
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.shadow_bias = 0.045
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_max_distance = 52.0
	sun.shadow_blur = 2.0
	add_child(sun)
	graphics.sky_material = sky_material
	graphics.configure(env, sun)

func _build_arena() -> void:
	if is_instance_valid(_arena_sky):
		var sky_palette: Array = MAP_SKY_PALETTES[ARENA_LAYOUT.sanitize_map(active_map_index)]
		_arena_sky.sky_top_color = sky_palette[0]
		_arena_sky.sky_horizon_color = sky_palette[1]
		_arena_sky.ground_horizon_color = sky_palette[1]
		_arena_sky.ground_bottom_color = Color(sky_palette[1]).darkened(0.4)
		if is_instance_valid(graphics):
			graphics.set_time_of_day(graphics.time_of_day) # the round's light on top of the map's sky
	var role_colors := {
		"floor": Color("#7B725F"),
		"wall": Color("#8A8478"),
		"stage": Color("#A59B88"),
		"platform": Color("#9A8F7C")
	}
	# The base boxes come from ArenaLayout, which the dedicated server also uses for every room.
	for box in ARENA_LAYOUT.base_boxes(active_map_index):
		_make_box(str(box.name), box.size, box.position, role_colors[str(box.role)])
	_apply_map_variant()

func _make_box(node_name: String, size: Vector3, position: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = position
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	shape_node.shape = shape
	body.add_child(shape_node)
	var mesh_node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_node.mesh = mesh
	arena_meshes.append(mesh_node)
	arena_colors.append(color)
	mesh_node.material_override = graphics.make_material(color)
	body.add_child(mesh_node)
	add_child(body)
	arena_bodies.append(body)

func _spawn_player() -> void:
	if not is_instance_valid(sfx):
		sfx = SFX_DIRECTOR.new()
		sfx.name = "SfxDirector"
		add_child(sfx)
	player = PLAYER_SCRIPT.new()
	player.name = "LocalPlayer"
	player.player_name = local_player_name
	var color_id := str(player_profile.get("avatar_color_id", "color_cyan"))
	var color_map := {
		"color_cyan": Color("#27D7E7"),
		"color_violet": Color("#9B70FF"),
		"color_orange": Color("#FF9B42"),
		"color_lime": Color("#A7E34B")
	}
	player.cosmetic_color = color_map.get(color_id, Color("#27D7E7"))
	var outfit_value: Variant = player_profile.get("outfit_id", null)
	player.cosmetic_outfit = "outfit_default" if outfit_value == null or str(outfit_value).is_empty() else str(outfit_value)
	var accessory_value: Variant = player_profile.get("accessory_id", null)
	player.cosmetic_accessory = "accessory_cap" if accessory_value == null or str(accessory_value).is_empty() else str(accessory_value)
	player.is_admin = local_admin_authorized
	admin_available = player.is_admin
	_load_weapon_skins()
	player.weapon_skins = _weapon_skins.duplicate()
	player.position = Vector3(0, 1.5, 6)
	player.swim_map_index = active_map_index
	player.reload_requested.connect(func(weapon_id: String):
		if is_instance_valid(network): network.request_reload(weapon_id))
	player.collected.connect(_on_collected)
	add_child(player)

func _start_random_event() -> void:
	if is_instance_valid(network) and network.is_authenticated:
		return
	var choices: Array[String] = ["DUCK_PARADE", "PINK_SKY", "CONFETTI_STORM", "LOW_GRAVITY", "BONK_MODE", "NPC_MODE", "DUCK_EXE", "METEOR_SHOWER", "ICE_WORLD", "FREEZE_FRAME", "DOUBLE_XP"]
	active_event = choices[rng.randi_range(0, choices.size() - 1)]
	event_left = EVENT_DURATION
	event_clock = EVENT_INTERVAL
	player.apply_event(active_event)
	if is_instance_valid(event_fx):
		event_fx.set_event(active_event)
	if active_event == "PINK_SKY":
		RenderingServer.set_default_clear_color(Color(0.20, 0.045, 0.18))
	if active_event == "DUCK_PARADE" or active_event == "DUCK_EXE":
		_spawn_duck_mascot()
	if active_event == "METEOR_SHOWER":
		_spawn_meteor_shower()
	if active_event == "METEOR_SHOWER":
		_show_meme_toast("LOOK UP! SPACE ROCKS ARE FALLING (DECORATIVE)")
	if active_event == "ICE_WORLD":
		_show_meme_toast("ICE WORLD: SLIPPERY SPEED MODE")
	if active_event == "DOUBLE_XP":
		_show_meme_toast("DOUBLE XP IS ACTIVE")
	if active_event == "BONK_MODE":
		_show_meme_toast("BONK! THE LAWS OF PHYSICS TOOK A BREAK.")
	if active_event == "NPC_MODE":
		_show_meme_toast("SIDE QUEST: COLLECT THE SHINY THINGS.")

func _spawn_duck_mascot() -> void:
	var packed: PackedScene = load("res://assets/DuckBeacon_Mascot.glb")
	if not packed:
		return
	var mascot := packed.instantiate()
	mascot.name = "DuckParadeMascot"
	mascot.position = Vector3(0, 2.2, -2)
	mascot.scale = Vector3.ONE * 0.01
	add_child(mascot)
	var tween := create_tween()
	tween.set_loops(4)
	tween.tween_property(mascot, "rotation:y", TAU, 1.4)
	tween.tween_property(mascot, "position:y", 3.0, 0.35)
	tween.tween_property(mascot, "position:y", 2.2, 0.35)
	_remove_mascot_later(mascot)

func _remove_mascot_later(mascot: Node3D) -> void:
	await get_tree().create_timer(EVENT_DURATION).timeout
	if is_instance_valid(mascot):
		mascot.queue_free()

func _end_event() -> void:
	active_event = ""
	event_left = 0.0
	event_clock = EVENT_INTERVAL
	player.apply_event("")
	if is_instance_valid(event_fx):
		event_fx.set_event("")
	RenderingServer.set_default_clear_color(Color(0.015, 0.025, 0.055))

func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)
	_ui_root = SCALED_ROOT.new()
	_ui_root.theme = UI_THEME.make_theme()
	hud_layer.add_child(_ui_root)
	var root: Control = _ui_root.content
	var touch: bool = _ui_root.is_touch
	var row_height: float = maxf(_ui_root.touch_target, 44.0) if touch else 44.0
	var parts: Dictionary = GAME_HUD.build(root, touch, _ui_root.touch_target, {"admin": admin_available})
	score_label = parts.score_label
	health_bar = parts.health_bar
	stamina_bar = parts.stamina_bar
	team_label = parts.team_label
	round_label = parts.round_label
	event_label = parts.event_label
	event_icon = parts.event_icon
	status_label = parts.status_label
	objective_label = parts.objective_label
	_notices = parts.notices
	kill_feed_container = parts.kill_feed_container
	equipped_weapon_label = parts.equipped_weapon_label
	money_label = parts.money_label
	weapon_icon = parts.weapon_icon
	grenade_button = parts.grenade_button
	death_label = parts.death_label
	lobby_button = parts.lobby_button
	_match_start.build(root, touch, _ui_root.touch_target, parts.card_clearance)
	_match_start.ready_pressed.connect(_on_ready_pressed)
	grenade_button.pressed.connect(_request_grenade)
	grenade_button.disabled = true
	_refresh_weapon_card(player.selected_weapon_id if is_instance_valid(player) else WEAPON_ORDER[0])

	var configured_server_host := _configured_server_host()
	var lobby: Dictionary = LOBBY_PANEL.build(root, row_height, {
		"modes": [["FREE FOR ALL", "ffa"], ["TEAM DEATHMATCH", "team_deathmatch"], ["KING OF THE HILL", "king_of_the_hill"], ["COMPETITIVE", "competitive"]],
		"qualities": ["AUTO", "LOW", "MEDIUM", "HIGH", "ULTRA"],
	})
	lobby_panel = lobby.panel
	network_status_label = lobby.network_status_label
	network_status_label.text = "MULTIPLAYER • Connecting..." if not configured_server_host.is_empty() else "MULTIPLAYER • Finding a server..."
	network_host_input = lobby.network_host_input
	network_host_input.text = configured_server_host
	room_code_input = lobby.room_code_input
	friend_name_input = lobby.friend_name_input
	room_status_label = lobby.room_status_label
	graphics_option = lobby.graphics_option
	graphics_option.select(["AUTO", "LOW", "MEDIUM", "HIGH", "ULTRA"].find(graphics.quality_setting))
	graphics_option.item_selected.connect(_on_graphics_selected)
	var mode_select: OptionButton = lobby.mode_select
	mode_select.item_selected.connect(func(index: int): selected_game_mode = str(mode_select.get_item_metadata(index)))
	lobby.connect_button.pressed.connect(_on_network_connect_pressed)
	lobby.create_room_button.pressed.connect(_on_create_room_pressed)
	lobby.quick_match_button.pressed.connect(_on_quick_match_pressed)
	lobby.join_button.pressed.connect(_on_join_room_pressed)
	lobby.invite_button.pressed.connect(_on_invite_friend_pressed)
	lobby.close_button.pressed.connect(_toggle_lobby)
	lobby_button.pressed.connect(_toggle_lobby)

	var board: Dictionary = SCOREBOARD_PANEL.build(root)
	scoreboard_panel = board.panel
	scoreboard_rows = board.rows
	scoreboard_local_stats = board.local_stats
	scoreboard_hint = board.hint
	_build_report_picker(root)
	spectate = SPECTATE_VIEW.new()
	spectate.name = "SpectateView"
	add_child(spectate)
	spectate.setup(root, self, _remote_states, remote_players)
	_refresh_scoreboard()
	_update_scoreboard_hint()
	parts.ScoreboardButton.pressed.connect(_toggle_scoreboard)
	_build_arsenal_panel(root)
	parts.ArsenalButton.pressed.connect(_toggle_arsenal)

	crosshair = CROSSHAIR_SCRIPT.new()
	crosshair.name = "Crosshair"
	root.add_child(crosshair)
	parts.PauseMenuButton.pressed.connect(_toggle_pause_menu)
	pause_menu = PAUSE_MENU_SCRIPT.new()
	pause_menu.resume_requested.connect(_toggle_pause_menu)
	pause_menu.leave_requested.connect(_on_leave_match_requested)
	pause_menu.sensitivity_changed.connect(_on_sensitivity_changed)
	pause_menu.input_settings_changed.connect(_on_input_settings_changed)
	pause_menu.bot_level_changed.connect(_on_bot_level_changed)
	hud_layer.add_child(pause_menu)
	# What left the screen is one tap (or ESC) away.
	if not touch:
		pause_menu.add_shortcut("ScoresShortcut", "SCORES", "scoreboard", _toggle_scoreboard)
	pause_menu.add_shortcut("ArsenalShortcut", "ARSENAL", "arsenal", _toggle_arsenal)
	pause_menu.add_shortcut("LobbyShortcut", "LOBBY", "lobby", _toggle_lobby)
	# Off by default: a 60 s measurement of this device (scripts/perf_probe.gd). Also starts with --perf / ?perf=1.
	pause_menu.add_shortcut("PerfShortcut", "PERF TEST", "view", _start_perf_probe)
	if PERF_PROBE.requested():
		call_deferred("_start_perf_probe")
	if touch:
		# The third-person switch left the screen too (it is rarely needed in a fight): "toggle_view".
		pause_menu.add_shortcut("ViewShortcut", "VIEW", "view", func(): if is_instance_valid(player): player.toggle_third_person())
	_apply_hud_opacity()
	_refresh_aim_assist_setting()
	if touch:
		_build_touch_controls(root)
	if admin_available:
		_build_admin_panel(root)
		parts.AdminButton.pressed.connect(_toggle_admin_panel)

func _build_arsenal_panel(root: Control) -> void:
	var touch: bool = is_instance_valid(_ui_root) and _ui_root.is_touch
	var row_height: float = maxf(_ui_root.touch_target, 44.0) if touch else 44.0
	arsenal_panel = HUD_PLATE.new()
	arsenal_panel.name = "ArcadeArsenal"
	arsenal_panel.accent = UI_THEME.WARM
	arsenal_panel.fill = UI_THEME.PANEL_DEEP
	arsenal_panel.anchor_left = 0.06
	arsenal_panel.anchor_right = 0.94
	arsenal_panel.anchor_top = 0.07
	arsenal_panel.anchor_bottom = 0.93
	arsenal_panel.offset_left = 0.0
	arsenal_panel.offset_right = 0.0
	arsenal_panel.offset_top = 0.0
	arsenal_panel.offset_bottom = 0.0
	arsenal_panel.visible = false
	arsenal_panel.z_index = 20
	arsenal_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(arsenal_panel)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 14)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arsenal_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)
	header.add_child(UI_ICONS.make("arsenal", 30.0, UI_THEME.WARM))
	var title := GAME_HUD.label(header, "ARSENAL  •  %d WEAPONS" % WEAPON_ORDER.size(), UI_THEME.SIZE_L, UI_THEME.INK, "bold")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var inspect_button := GAME_HUD.button(header, "RotatePreview", "rotate", "", "", UI_THEME.ACCENT, Vector2(row_height, row_height))
	inspect_button.tooltip_text = "Rotate preview"
	inspect_button.pressed.connect(func():
		if is_instance_valid(_arsenal_preview):
			_arsenal_preview.rotate_model()
	)
	var close_button := GAME_HUD.button(header, "ArsenalClose", "close", "", "", UI_THEME.MUTED, Vector2(row_height, row_height))
	close_button.tooltip_text = "Close"
	close_button.pressed.connect(_toggle_arsenal)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.1
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	var cell := maxf(row_height + 10.0, 66.0)
	_arsenal_buttons.clear()
	for weapon_id: String in WEAPON_ORDER:
		var weapon_button := GAME_HUD.button(grid, "Weapon_" + weapon_id, UI_ICONS.weapon_name(weapon_id), "", "", UI_THEME.INK, Vector2(cell * 1.5, cell))
		weapon_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		weapon_button.tooltip_text = WEAPON_CATALOG.display_name(weapon_id)
		weapon_button.pressed.connect(_preview_arsenal_weapon.bind(weapon_id))
		_arsenal_buttons[weapon_id] = weapon_button
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_stretch_ratio = 1.3
	detail.add_theme_constant_override("separation", 6)
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(detail)
	_arsenal_weapon_label = GAME_HUD.label(detail, "", UI_THEME.SIZE_M, UI_THEME.INK, "bold")
	_arsenal_weapon_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_arsenal_preview = ARSENAL_PREVIEW.new()
	_arsenal_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arsenal_preview.custom_minimum_size.y = 100
	detail.add_child(_arsenal_preview)
	var skin_title := GAME_HUD.label(detail, "SKIN", UI_THEME.SIZE_S, UI_THEME.MUTED, "bold")
	skin_title.name = "SkinTitle"
	_skin_flow = HFlowContainer.new()
	_skin_flow.name = "SkinChoices"
	_skin_flow.add_theme_constant_override("h_separation", 6)
	_skin_flow.add_theme_constant_override("v_separation", 6)
	detail.add_child(_skin_flow)
	_skin_buttons.clear()
	var standard := _make_skin_button("", "STANDARD", UI_THEME.MUTED)
	_skin_buttons[""] = standard
	for skin_id: String in WEAPON_SKINS.ORDER:
		_skin_buttons[skin_id] = _make_skin_button(skin_id, WEAPON_SKINS.skin_name(skin_id), WEAPON_SKINS.rarity_color(skin_id))
	_arsenal_equip = GAME_HUD.button(detail, "EquipButton", "check", "Equip", "", UI_THEME.OK, Vector2(0.0, row_height + 4.0))
	_arsenal_equip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arsenal_equip.pressed.connect(func(): _select_weapon(_arsenal_choice))


func _preview_arsenal_weapon(weapon_id: String) -> void:
	_arsenal_choice = weapon_id
	var stats: Dictionary = PLAYER_SCRIPT.WEAPON_STATS[weapon_id]
	var current: bool = is_instance_valid(player) and player.selected_weapon_id == weapon_id
	_arsenal_weapon_label.text = "%s\n%s\n%s" % [WEAPON_CATALOG.display_name(weapon_id), WEAPON_CATALOG.role(weapon_id), WEAPON_CATALOG.summary(weapon_id)]
	_arsenal_equip.caption = "Equipped" if current else "Equip"
	_arsenal_equip.disabled = current
	if active_room_mode == "competitive":
		var buy_action: Dictionary = COMPETITIVE_HUD.arsenal_action(weapon_id, _comp_owned.has(weapon_id), current, _comp_money, _comp_phase in [COMPETITIVE_HUD.PHASE_FREEZE, COMPETITIVE_HUD.PHASE_WARMUP])
		_arsenal_equip.caption = str(buy_action.caption)
		_arsenal_equip.disabled = bool(buy_action.disabled)
		_arsenal_weapon_label.text += "\nPRICE $%d%s" % [WEAPON_CATALOG.price(weapon_id), "  •  OWNED" if _comp_owned.has(weapon_id) else ""]
	for id in _arsenal_buttons.keys():
		var weapon_button: Button = _arsenal_buttons[id]
		weapon_button.selected = id == weapon_id
		weapon_button.badge = UI_THEME.OK if is_instance_valid(player) and player.selected_weapon_id == id else Color.TRANSPARENT
	_arsenal_preview.show_weapon(weapon_id, stats.get("color", Color.WHITE), str(_weapon_skins.get(weapon_id, "")))
	_refresh_skin_buttons()


## The server's answer: only skins it accepted are seen by other players, so the own screen follows it
## (the saved file is left alone, a later session with more XP can use the skins again).
func _on_skins_confirmed(accepted: Dictionary) -> void:
	for weapon_id in WEAPON_ORDER:
		var wanted := str(accepted.get(weapon_id, ""))
		if str(_weapon_skins.get(weapon_id, "")) != wanted:
			if wanted.is_empty():
				_weapon_skins.erase(weapon_id)
			else:
				_weapon_skins[weapon_id] = wanted
			if is_instance_valid(player):
				player.set_weapon_skin(weapon_id, wanted)
	if is_instance_valid(_arsenal_preview) and not _arsenal_choice.is_empty():
		_refresh_skin_buttons()


func _career_xp() -> int:
	return progression.total_xp if is_instance_valid(progression) else 0


func _load_weapon_skins() -> void:
	var saved: Variant = JSON.parse_string(str(USER_SETTINGS.read_value("loadout", "weapon_skins", "{}")))
	# Only the shape is checked here (the career XP arrives from the server later). What other players see
	# is decided by the server, which checks the XP itself; a hand-edited file only changes your own screen.
	_weapon_skins = WEAPON_SKINS.clean_selection(saved, WEAPON_ORDER, 1 << 30)


func _make_skin_button(skin_id: String, caption: String, tint: Color) -> Button:
	var button := Button.new()
	button.name = "Skin_" + (skin_id if not skin_id.is_empty() else "standard")
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, 34.0)
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", tint)
	button.pressed.connect(_choose_skin.bind(skin_id))
	_skin_flow.add_child(button)
	return button


## Marks the chosen skin of the previewed weapon and shows what is still locked (and at which rank).
func _refresh_skin_buttons() -> void:
	var chosen := str(_weapon_skins.get(_arsenal_choice, ""))
	var career := _career_xp()
	for skin_id in _skin_buttons.keys():
		var button: Button = _skin_buttons[skin_id]
		var unlocked := WEAPON_SKINS.is_unlocked(skin_id, career)
		var base_name := WEAPON_SKINS.skin_name(skin_id)
		if unlocked:
			button.text = base_name + ("  (ON)" if skin_id == chosen else "")
			button.modulate = Color.WHITE
		else:
			var rank: Dictionary = _rank_for_total_xp(WEAPON_SKINS.min_xp(skin_id))
			button.text = "%s  [%s]" % [base_name, str(rank.current.id).to_upper()]
			button.modulate = Color(0.6, 0.62, 0.68, 1.0)


func _choose_skin(skin_id: String) -> void:
	if _arsenal_choice.is_empty():
		return
	if not WEAPON_SKINS.is_unlocked(skin_id, _career_xp()):
		var rank: Dictionary = _rank_for_total_xp(WEAPON_SKINS.min_xp(skin_id))
		_show_meme_toast("SKIN LOCKED • REACH %s RANK (%d XP)" % [str(rank.current.id).to_upper(), WEAPON_SKINS.min_xp(skin_id)])
		return
	if skin_id.is_empty():
		_weapon_skins.erase(_arsenal_choice)
	else:
		_weapon_skins[_arsenal_choice] = skin_id
	USER_SETTINGS.write_value("loadout", "weapon_skins", JSON.stringify(_weapon_skins))
	if is_instance_valid(player):
		player.set_weapon_skin(_arsenal_choice, skin_id)
	if is_instance_valid(network):
		network.request_set_skins(_weapon_skins)
	var stats: Dictionary = PLAYER_SCRIPT.WEAPON_STATS[_arsenal_choice]
	_arsenal_preview.show_weapon(_arsenal_choice, stats.get("color", Color.WHITE), skin_id)
	_refresh_skin_buttons()


func _inspect_current_weapon() -> void:
	if is_instance_valid(player):
		player.inspect_weapon()

func _toggle_arsenal() -> void:
	if not is_instance_valid(arsenal_panel):
		return
	arsenal_panel.visible = not arsenal_panel.visible
	if is_instance_valid(player):
		player.set_arsenal_open(arsenal_panel.visible)
	if arsenal_panel.visible:
		_preview_arsenal_weapon(player.selected_weapon_id if is_instance_valid(player) else WEAPON_ORDER[0])
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not OS.has_feature("mobile") and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_admin_panel(root: Control) -> void:
	admin_hint = _make_label(root, "F8  •  FIXERPLY ADMIN", Vector2(22, 198), 13)
	admin_hint.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25))
	admin_panel = PanelContainer.new()
	admin_panel.name = "AdminPowerPanel"
	admin_panel.anchor_left = 0.69
	admin_panel.anchor_right = 0.985
	admin_panel.anchor_top = 0.16
	admin_panel.anchor_bottom = 0.91
	admin_panel.offset_left = 0
	admin_panel.offset_right = 0
	admin_panel.offset_top = 0
	admin_panel.offset_bottom = 0
	admin_panel.custom_minimum_size = Vector2(330, 0)
	admin_panel.visible = false
	root.add_child(admin_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	admin_panel.add_child(column)
	var title := Label.new()
	title.text = "⚡ ADMIN POWER PANEL"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(0.45, 0.95, 1.0))
	column.add_child(title)
	var note := Label.new()
	note.text = "EDITOR TEST MODE • F8 TO CLOSE"
	note.add_theme_font_size_override("font_size", 10)
	note.add_theme_color_override("font_color", Color(0.7, 0.78, 0.9))
	column.add_child(note)
	_admin_button(column, "Toggle Fly Mode", _admin_toggle_fly)
	_admin_button(column, "Toggle God Mode Flag", _admin_toggle_god_mode)
	_admin_button(column, "Equip / Remove Thor Hammer", _admin_toggle_hammer)
	_admin_button(column, "Lightning Show", _admin_lightning_show)
	_admin_button(column, "UFO Abduction Troll", _admin_ufo_troll)
	_admin_button(column, "Duck Army", _admin_duck_army)
	_admin_button(column, "Bounce Player (Troll)", _admin_bounce_player)
	_admin_button(column, "Reset Player Position", _admin_reset_player)
	_admin_button(column, "Cycle Map: %s" % _map_name(), _admin_cycle_map)
	_admin_button(column, "Event: LOW GRAVITY", func(): _admin_trigger_event("LOW_GRAVITY"))
	_admin_button(column, "Event: BONK MODE", func(): _admin_trigger_event("BONK_MODE"))
	_admin_button(column, "Event: METEOR SHOWER", func(): _admin_trigger_event("METEOR_SHOWER"))
	_admin_button(column, "Event: ICE WORLD", func(): _admin_trigger_event("ICE_WORLD"))
	_admin_button(column, "Event: FREEZE FRAME", func(): _admin_trigger_event("FREEZE_FRAME"))
	_admin_button(column, "Event: CONFETTI STORM", func(): _admin_trigger_event("CONFETTI_STORM"))
	_admin_button(column, "Event: DOUBLE XP", func(): _admin_trigger_event("DOUBLE_XP"))
	_admin_button(column, "Stop Current Event", _end_event)
	_admin_button(column, "Close Panel", _toggle_admin_panel)

func _admin_button(parent: VBoxContainer, caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0, 32)
	button.pressed.connect(action)
	parent.add_child(button)

func _admin_toggle_fly() -> void:
	if not admin_available or not is_instance_valid(player):
		return
	player.set_admin_fly(not player.admin_fly_enabled)
	_show_meme_toast("ADMIN FLY: %s" % ("ON" if player.admin_fly_enabled else "OFF"))

func _admin_toggle_god_mode() -> void:
	if not admin_available or not is_instance_valid(player):
		return
	player.admin_god_mode = not player.admin_god_mode
	_show_meme_toast("GOD MODE FLAG: %s" % ("ON" if player.admin_god_mode else "OFF"))

func _admin_toggle_hammer() -> void:
	if admin_available and is_instance_valid(player):
		player.toggle_admin_hammer()
		_show_meme_toast("THOR HAMMER %s" % ("EQUIPPED" if player.admin_hammer_equipped else "REMOVED"))

func _admin_lightning_show() -> void:
	if not admin_available or not is_instance_valid(player):
		return
	var bolt := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.35, 0.8, 1.0)
	material.emission_enabled = true
	material.emission = Color(0.18, 0.65, 1.0)
	material.emission_energy_multiplier = 5.0
	bolt.surface_begin(Mesh.PRIMITIVE_LINES, material)
	var points := [Vector3(0, 8, 0), Vector3(0.8, 6.4, 0.2), Vector3(-0.5, 4.7, -0.2), Vector3(0.35, 2.8, 0.25), Vector3(0, 0.1, 0)]
	for i in range(points.size() - 1):
		bolt.surface_add_vertex(points[i])
		bolt.surface_add_vertex(points[i + 1])
	bolt.surface_end()
	var visual := MeshInstance3D.new()
	visual.mesh = bolt
	visual.global_position = player.global_position - player.global_basis.z * 5.0
	add_child(visual)
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.25, 0.65, 1.0)
	flash.light_energy = 5.0
	flash.omni_range = 12.0
	visual.add_child(flash)
	var tween := create_tween()
	tween.tween_interval(0.22)
	tween.tween_callback(visual.queue_free)
	_show_meme_toast("THUNDER STRIKE! ⚡ (VISUAL EFFECT)")

func _admin_ufo_troll() -> void:
	if not admin_available or not is_instance_valid(player):
		return
	var ufo := Node3D.new()
	ufo.name = "AdminUFO"
	var disc := MeshInstance3D.new()
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 1.35
	disc_mesh.bottom_radius = 1.0
	disc_mesh.height = 0.22
	disc.mesh = disc_mesh
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.25, 0.72, 0.9)
	metal.metallic = 0.8
	disc.material_override = metal
	ufo.add_child(disc)
	var dome := MeshInstance3D.new()
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 0.62
	dome_mesh.height = 0.7
	dome.mesh = dome_mesh
	dome.position.y = 0.28
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.35, 0.9, 1.0, 0.72)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dome.material_override = glass
	ufo.add_child(dome)
	ufo.global_position = player.global_position + Vector3(0, 10, 0)
	add_child(ufo)
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(ufo, "global_position", player.global_position + Vector3(0, 3.5, 0), 1.0)
	tween.tween_interval(1.0)
	tween.tween_property(ufo, "global_position", player.global_position + Vector3(0, 10, 0), 1.0)
	tween.tween_callback(ufo.queue_free)
	_show_meme_toast("UFO HAS ACQUIRED THE MAIN CHARACTER 🛸")

func _admin_duck_army() -> void:
	if not admin_available or not is_instance_valid(player):
		return
	var packed: PackedScene = load("res://assets/DuckBeacon_Mascot.glb")
	if not packed:
		return
	for i in range(6):
		var duck := packed.instantiate()
		duck.name = "AdminDuck_%02d" % i
		duck.scale = Vector3.ONE * 0.008
		var angle := TAU * float(i) / 6.0
		duck.global_position = player.global_position + Vector3(cos(angle) * 3.0, 1.0 + float(i % 2), sin(angle) * 3.0)
		add_child(duck)
		var tween := create_tween().set_loops(3)
		tween.tween_property(duck, "rotation:y", TAU, 1.5)
		_remove_mascot_later(duck)
	_show_meme_toast("THE DUCK ARMY HAS ARRIVED 🦆")

func _admin_bounce_player() -> void:
	if admin_available and is_instance_valid(player):
		player.velocity.y = 14.0
		_show_meme_toast("BONK! UP YOU GO.")

func _admin_reset_player() -> void:
	if admin_available and is_instance_valid(player):
		player.global_position = Vector3(0, 1.5, 6)
		player.velocity = Vector3.ZERO
		_show_meme_toast("PLAYER RESET")

func _admin_trigger_event(event_id: String) -> void:
	if (is_instance_valid(network) and network.is_authenticated) or not admin_available or not is_instance_valid(player):
		return
	active_event = event_id
	event_left = EVENT_DURATION * 2.0
	event_clock = EVENT_INTERVAL
	player.apply_event(event_id)
	if is_instance_valid(event_fx):
		event_fx.set_event(event_id)
	if event_id == "DUCK_EXE" or event_id == "DUCK_PARADE":
		_spawn_duck_mascot()
	if event_id == "METEOR_SHOWER":
		_spawn_meteor_shower()
	if event_id == "PINK_SKY":
		RenderingServer.set_default_clear_color(Color(0.20, 0.045, 0.18))
	_show_meme_toast("ADMIN EVENT: %s" % EVENT_NAMES.get(event_id, event_id))

func _admin_cycle_map() -> void:
	if not admin_available:
		return
	if is_instance_valid(network) and network.is_authenticated:
		# The server builds the map for the whole room, so a local-only change would desync the player.
		_show_meme_toast("ONLINE: MAP IS SET WHEN THE ROOM IS CREATED")
		return
	active_map_index = (active_map_index + 1) % MAP_NAMES.size()
	_rebuild_arena()
	if is_instance_valid(player):
		player.swim_map_index = active_map_index
		# The new layout can put solids where the player stands, so return to the spawn point.
		player.global_position = Vector3(0, 1.5, 6)
		player.velocity = Vector3.ZERO
	if is_instance_valid(admin_panel):
		for child in admin_panel.find_children("Button", "Button", true, false):
			if child is Button and child.text.begins_with("Cycle Map:"):
				child.text = "Cycle Map: %s" % _map_name()
	_show_meme_toast("MAP: %s" % _map_name())

## Frees the arena base and the map layout, then builds both again for `active_map_index`.
func _rebuild_arena() -> void:
	for body in arena_bodies:
		if is_instance_valid(body):
			body.queue_free()
	arena_bodies.clear()
	arena_meshes.clear()
	arena_colors.clear()
	for extra in map_extras:
		if is_instance_valid(extra):
			extra.queue_free()
	map_extras.clear()
	_build_arena()

## Where the player is ("B SITE", "BLUE GATE", "INN ROOF"), shown at the top of the HUD in the zone colour.
var _callout_color: Color = UI_THEME.MUTED
var _callout_name := "CITADEL DISTRICT"
var _callout_next_ms := 0


func _callout_text() -> String:
	var now := Time.get_ticks_msec()
	if now >= _callout_next_ms:
		_callout_next_ms = now + 150
		var camera := get_viewport().get_camera_3d()
		if camera != null and is_instance_valid(player):
			# While spectating the camera is the watched player's, so the name follows what is on screen.
			var spot: Vector3 = camera.global_position
			if camera == player.view_camera():
				spot = player.global_position + Vector3(0.0, 0.1, 0.0)
			else:
				spot.y -= 1.55
			var found: Dictionary = ARENA_LAYOUT.callout_at(active_map_index, spot)
			_callout_name = str(found.name)
			_callout_color = found.color
	return _callout_name


func _map_name() -> String:
	return MAP_NAMES[clampi(active_map_index, 0, MAP_NAMES.size() - 1)]

func _apply_map_variant() -> void:
	var map_root: Node3D = MAP_WORLD_SCRIPT.build(self, active_map_index)
	map_extras.append(map_root)
	if not OS.get_cmdline_user_args().has("--server"):
		# Before the static merge below: the town replaces the painted clock hands, which cannot be taken out of a batch.
		_town = OX_TOWN.new()
		add_child(_town)
		_town.setup(map_root, OX_TOWN.density_for(OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()))
		if is_instance_valid(graphics):
			_town.set_detail(float(graphics.settings().crowd))
		map_extras.append(_town)
	# Footsteps: the base boxes and the generated map each get the map's ground (wood by name).
	for body in arena_bodies:
		if is_instance_valid(body):
			FOOTSTEPS.tag_tree(body, active_map_index)
	FOOTSTEPS.tag_tree(map_root, active_map_index)
	if not OS.get_cmdline_user_args().has("--server"):
		# Occluders first: they are read from the single boxes that the merge replaces.
		var occluders: Dictionary = MAP_OCCLUDERS.build(self, [map_root] + arena_bodies)
		if occluders.node != null:
			map_extras.append(occluders.node)
		# What a wall hides is not drawn. OXENWAR_OCCLUSION=0 turns this off to compare.
		get_viewport().use_occlusion_culling = OS.get_environment("OXENWAR_OCCLUSION") != "0"
		# Water and waterfalls are client-side visuals with their own shaders; the merge below leaves them alone.
		# Ripple follows the quality tier (graphics_manager.gd); phones never get it.
		preload("res://scripts/maps/water_visuals.gd").apply(map_root, not bool(graphics.settings().water_ripple), float(graphics.settings().water_detail_range))
		# Plinth and cornice: render-only pieces that the merge below folds into the walls' own batches.
		preload("res://scripts/maps/trim_visuals.gd").apply(map_root, int(graphics.settings().trim))
		# Real relief on bricks, stone blocks and paving near the camera; scans the boxes the merge below replaces.
		_relief = preload("res://scripts/maps/relief_visuals.gd").attach(map_root, graphics.settings())
		# Water sound and pooled spray; the limits follow the quality tier, also when it changes mid-match.
		_water_effects = preload("res://scripts/maps/water_effects.gd").attach(map_root, graphics.settings())
		if not graphics.quality_changed.is_connected(_refresh_water_effects):
			graphics.quality_changed.connect(_refresh_water_effects)
		preload("res://scripts/static_world_batcher.gd").merge_static(map_root)

func _refresh_water_effects(_quality: String = "") -> void:
	if is_instance_valid(_relief) and is_instance_valid(graphics):
		_relief.configure(graphics.settings())
	if is_instance_valid(_water_effects) and is_instance_valid(graphics):
		_water_effects.configure(graphics.settings())


func _spawn_meteor_shower() -> void:
	for i in range(7):
		var meteor := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.32
		mesh.height = 0.64
		meteor.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(1.0, 0.42, 0.12)
		material.emission_enabled = true
		material.emission = Color(1.0, 0.18, 0.04)
		material.emission_energy_multiplier = 2.2
		meteor.material_override = material
		meteor.position = Vector3(rng.randf_range(-14, 14), 13 + i * 0.7, rng.randf_range(-11, 11))
		add_child(meteor)
		var target := Vector3(meteor.position.x + rng.randf_range(-2, 2), 0.2, meteor.position.z + rng.randf_range(-2, 2))
		var tween := create_tween()
		tween.tween_property(meteor, "position", target, rng.randf_range(1.0, 1.8))
		tween.tween_callback(meteor.queue_free)

func _make_label(parent: Control, text_value: String, pos: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.text = text_value
	label.position = pos
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.88, 0.97, 1.0))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(label)
	return label

func _build_touch_controls(root: Control) -> void:
	# Sizes come from the real screen: `m` is the smallest comfortable touch size (about 7.6 mm), the
	# main actions are bigger. See scripts/ui/ui_platform.gd.
	var m: float = maxf(_ui_root.touch_target, 56.0) if is_instance_valid(_ui_root) else 64.0
	var primary := m * 1.2
	var fire_size := m * 1.6
	var gap := GAME_HUD.TOUCH_GAP
	var edge := GAME_HUD.TOUCH_EDGE
	var joystick := MobileJoystick.new()
	joystick.name = "StandoffStyleMovementJoystick"
	# Never smaller than the joystick's own minimum size, or it would grow past the bottom edge.
	var stick := maxf(m * 2.6, GAME_HUD.TOUCH_JOYSTICK_MIN)
	GAME_HUD.place(joystick, 0.0, 1.0, edge, -(stick + edge), stick, stick)
	joystick.vector_changed.connect(_set_mobile_move_input)
	root.add_child(joystick)

	# Six buttons instead of eleven (like Standoff / CS:GO mobile): Fire, Aim, Jump, Reload, Slide and
	# Swap weapon. Sprint comes from pushing the stick to its edge, Dash from a double tap on Jump.
	var center_offset := (fire_size - primary) * 0.5
	var second_column := edge + fire_size + gap
	_add_touch_button(root, "fire", "hit", "Fire", Vector2(edge, edge + primary * 0.5), Vector2(fire_size, fire_size), true, UI_THEME.DANGER)
	_add_touch_button(root, "jump", "jump", "Jump", Vector2(edge + fire_size * 0.5 - primary * 0.5, edge + primary * 0.5 + fire_size + gap), Vector2(primary, primary), false, UI_THEME.ACCENT)
	_add_touch_aim_button(root, Vector2(second_column, edge + primary * 0.5 + center_offset + primary + gap), Vector2(primary, primary))
	_add_touch_button(root, "reload", "reload", "Reload", Vector2(second_column, edge + primary * 0.5 + center_offset), Vector2(primary, primary), false, UI_THEME.ACCENT)
	_add_touch_button(root, "slide", "slide", "Slide", Vector2(second_column + primary + gap, edge + primary * 0.5 + center_offset + (primary + gap) * 0.5), Vector2(m, m), true, UI_THEME.ACCENT)
	# Plant/defuse only matters in objective modes, so it sits above the weapon card and is shown on demand.
	_add_touch_button(root, "objective_interact", "interact", "Use", Vector2(0.0, 0.0), Vector2(m * 1.4, m), false, UI_THEME.WARM)
	var use_button: Button = root.find_child("Touch_objective_interact", false, false)
	GAME_HUD.place(use_button, 0.5, 1.0, -m * 0.7, -(96.0 + gap + m), m * 1.4, m)
	use_button.visible = false
	_touch_use_button = use_button
	# The carrier can also put the core down: a small button left of Use, shown only while carrying.
	_add_touch_button(root, "objective_drop", "interact", "Drop", Vector2(0.0, 0.0), Vector2(m * 1.1, m), false, UI_THEME.ACCENT)
	var drop_button: Button = root.find_child("Touch_objective_drop", false, false)
	GAME_HUD.place(drop_button, 0.5, 1.0, -m * 0.7 - gap - m * 1.1, -(96.0 + gap + m), m * 1.1, m)
	drop_button.visible = false
	_touch_drop_button = drop_button
	# Two small switches in the top-right corner, under the system icons.
	var row_top := m + 26.0
	var row_x := edge
	_add_touch_button(root, "weapon_next", "weapon_next", "Swap", Vector2(row_x, row_top), Vector2(m, m), false, UI_THEME.ACCENT, true)
	row_x += m + gap
	_build_emote_wheel(root, Vector2(row_x, row_top), m)
	_enable_multitouch(root)

## Every HUD button reads its own finger, so a thumb on the stick never blocks the other buttons.
func _enable_multitouch(node: Node) -> void:
	for child in node.get_children():
		if child is Button and child.get("multitouch") != null:
			child.set("multitouch", true)
		_enable_multitouch(child)

## The AIM button is a toggle: touch has no right mouse button, and holding ADS would take a thumb
## away from look or fire.
func _add_touch_aim_button(root: Control, offset: Vector2, button_size: Vector2) -> void:
	var button: Button = GAME_HUD.button(root, "TouchAimButton", "aim", "Aim", "", UI_THEME.ACCENT, button_size)
	button.toggle_mode = true
	GAME_HUD.place(button, 1.0, 1.0, -(offset.x + button_size.x), -(offset.y + button_size.y), button_size.x, button_size.y)
	button.toggled.connect(func(on: bool):
		button.selected = on
		if is_instance_valid(player):
			player.set_touch_aim(on))
	_touch_aim_button = button

## Two quick taps on Jump are a dash (the Dash button is gone from the phone layout).
func _on_touch_jump_down() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_touch_jump_ms <= DASH_DOUBLE_TAP_MS:
		_last_touch_jump_ms = 0
		Input.action_press("dash")
		get_tree().create_timer(0.08).timeout.connect(func(): Input.action_release("dash"))
	else:
		_last_touch_jump_ms = now

func _release_all_touch_actions() -> void:
	if is_instance_valid(_touch_aim_button) and _touch_aim_button.button_pressed:
		_touch_aim_button.button_pressed = false
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "dash", "sprint", "slide", "fire", "throw_grenade", "objective_interact", "objective_drop"]:
		if InputMap.has_action(action):
			Input.action_release(action)

func _set_mobile_move_input(value: Vector2) -> void:
	var x := clampf(value.x, -1.0, 1.0)
	var y := clampf(value.y, -1.0, 1.0)
	# Pushing the stick to its edge while going forward sprints (no separate Sprint button, as in
	# Standoff / PUBG Mobile).
	if value.length() >= SPRINT_STICK_EDGE and y < -0.35:
		Input.action_press("sprint")
	else:
		Input.action_release("sprint")
	# Always release the opposite direction before pressing the new one.
	# Otherwise a direct left-to-right (or forward-to-back) drag can leave
	# both actions held and cancel movement in Input.get_vector().
	if x < -0.01:
		Input.action_release("move_right")
		Input.action_press("move_left", -x)
	elif x > 0.01:
		Input.action_release("move_left")
		Input.action_press("move_right", x)
	else:
		Input.action_release("move_left")
		Input.action_release("move_right")
	if y < -0.01:
		Input.action_release("move_back")
		Input.action_press("move_forward", -y)
	elif y > 0.01:
		Input.action_release("move_forward")
		Input.action_press("move_back", y)
	else:
		Input.action_release("move_forward")
		Input.action_release("move_back")

func _build_emote_wheel(root: Control, trigger_offset: Vector2, m: float) -> void:
	var wheel_size := 276.0
	emote_wheel = Control.new()
	emote_wheel.name = "EmoteRadialWheel"
	GAME_HUD.place(emote_wheel, 1.0, 0.5, -(wheel_size + 16.0), -wheel_size * 0.5, wheel_size, wheel_size)
	emote_wheel.visible = false
	emote_wheel.z_index = 30
	root.add_child(emote_wheel)
	var back := Panel.new()
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back_style := StyleBoxFlat.new()
	back_style.bg_color = Color(0.012, 0.035, 0.06, 0.94)
	back_style.border_color = UI_THEME.ACCENT_DIM
	back_style.set_border_width_all(2)
	back_style.set_corner_radius_all(int(wheel_size * 0.5))
	back.add_theme_stylebox_override("panel", back_style)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emote_wheel.add_child(back)
	# Eight emotes around the ring, clockwise from the top (order comes from the shared catalog).
	var choices: Array = []
	for index in range(EMOTE_CATALOG.IDS.size()):
		var emote_key: String = EMOTE_CATALOG.IDS[index]
		var angle := TAU * float(index) / float(EMOTE_CATALOG.IDS.size())
		choices.append({"id": emote_key, "label": EMOTE_CATALOG.LABELS[emote_key], "icon": EMOTE_CATALOG.ICONS[emote_key], "dir": Vector2(sin(angle), -cos(angle))})
	var center := Vector2(wheel_size, wheel_size) * 0.5
	var button_size := 62.0
	for choice in choices:
		var button: Button = GAME_HUD.button(emote_wheel, "Emote_" + str(choice.id), str(choice.icon), str(choice.label), "", UI_THEME.ACCENT, Vector2(button_size, button_size))
		button.position = center + (choice.dir as Vector2) * (wheel_size * 0.5 - button_size * 0.5 - 12.0) - Vector2(button_size, button_size) * 0.5
		button.pressed.connect(_select_mobile_emote.bind(str(choice.id)))
	var close: Button = GAME_HUD.button(emote_wheel, "EmoteClose", "close", "", "", UI_THEME.MUTED, Vector2(m, m))
	close.position = center - Vector2(m, m) * 0.5
	close.pressed.connect(_toggle_emote_wheel)

	emote_wheel_button = GAME_HUD.button(root, "EmoteButton", "emote", "Emote", "", UI_THEME.ACCENT, Vector2(m, m))
	GAME_HUD.place(emote_wheel_button, 1.0, 0.0, -(trigger_offset.x + m), trigger_offset.y, m, m)
	emote_wheel_button.pressed.connect(_toggle_emote_wheel)

func _toggle_emote_wheel() -> void:
	if is_instance_valid(emote_wheel):
		emote_wheel.visible = not emote_wheel.visible

func _select_mobile_emote(emote_id: String) -> void:
	if is_instance_valid(player):
		player.play_emote(emote_id)
	if is_instance_valid(emote_wheel):
		emote_wheel.visible = false

## In-game phone buttons rest translucent (the scene shows through) and fill up under a finger.
const TOUCH_REST_OPACITY := 0.62


## Passive (dim) phone buttons: the ones whose action would be refused for lack of stamina right now. They stay
## pressable, the server decides; this only tells the player why nothing happens. The numbers are the same costs
## the player and the server body check.
func _update_touch_button_states() -> void:
	if not is_instance_valid(player) or not is_instance_valid(_ui_root) or not _ui_root.is_touch:
		return
	var stamina: float = player.stamina
	var states := {
		"Touch_slide": stamina < player.SLIDE_STAMINA_COST,
		"Touch_jump": stamina < 8.0,
	}
	for button_name: String in states:
		# Looked up once per HUD build, not by searching the whole interface every frame.
		var button: Button = _touch_state_buttons.get(button_name)
		if not is_instance_valid(button):
			button = _ui_root.find_child(button_name, true, false) as Button
			_touch_state_buttons[button_name] = button
		if button != null and "passive" in button:
			button.passive = bool(states[button_name]) and not player.is_dead


func _add_touch_button(root: Control, action: String, icon: String, caption: String, offset: Vector2, button_size: Vector2, hold_action: bool, tint: Color, top_right: bool = false) -> void:
	var button: Button = GAME_HUD.button(root, "Touch_" + action, icon, caption, "", tint, button_size)
	button.rest_opacity = TOUCH_REST_OPACITY
	if top_right:
		# offset.x is the distance from the right edge, offset.y the distance from the top.
		GAME_HUD.place(button, 1.0, 0.0, -(offset.x + button_size.x), offset.y, button_size.x, button_size.y)
	else:
		# offset is the distance from the bottom-right corner.
		GAME_HUD.place(button, 1.0, 1.0, -(offset.x + button_size.x), -(offset.y + button_size.y), button_size.x, button_size.y)
	if action == "weapon_next":
		button.pressed.connect(_cycle_weapon.bind(1))
	else:
		# Held actions (fire, sprint, slide) and taps (jump, dash, reload) both follow the finger.
		button.button_down.connect(func(): Input.action_press(action))
		button.button_up.connect(func(): Input.action_release(action))
		button.tree_exiting.connect(func(): Input.action_release(action))
		if action == "objective_interact":
			# Input.action_press() raises no input event, so _unhandled_input never sees this button.
			button.button_down.connect(_request_objective)
		if action == "objective_drop":
			button.button_down.connect(_request_core_drop)
		if action == "jump":
			button.button_down.connect(_on_touch_jump_down)
		if action == "fire":
			# Slide the fire thumb to keep turning the view while shooting.
			button.touch_dragged.connect(func(relative: Vector2, speed: float):
				if is_instance_valid(player):
					player.apply_touch_drag(relative, speed))

## One path for the keyboard (G), the HUD chip and touch. The server decides whether the throw
## happens (5 s cooldown per player); the client only mirrors that cooldown on the chip.
func _request_grenade() -> void:
	if not is_instance_valid(network) or not network.is_authenticated or not is_instance_valid(player):
		return
	network.request_grenade_throw(-player.global_basis.z + Vector3.UP * 0.12)
	var now := Time.get_ticks_msec()
	if now - _grenade_used_ms >= GRENADE_COOLDOWN_MS:
		_grenade_used_ms = now
	if is_instance_valid(sfx):
		sfx.play_recorded("throw", -8.0)

func _refresh_weapon_card(weapon_id: String) -> void:
	if is_instance_valid(equipped_weapon_label):
		equipped_weapon_label.text = WEAPON_CATALOG.display_name(weapon_id)
	if is_instance_valid(weapon_icon) and UI_ICONS.has(UI_ICONS.weapon_name(weapon_id)):
		weapon_icon.texture = UI_ICONS.texture(UI_ICONS.weapon_name(weapon_id))

func _toggle_lobby() -> void:
	if not is_instance_valid(lobby_panel):
		return
	var opening: bool = not lobby_panel.visible
	lobby_panel.visible = opening
	var arsenal_open: bool = is_instance_valid(arsenal_panel) and arsenal_panel.visible
	if is_instance_valid(player):
		player.set_arsenal_open(opening or arsenal_open)
	if opening:
		_release_all_touch_actions()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not arsenal_open and not OS.has_feature("mobile") and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Time of day, the vote between rounds and the start of the next round (all decided by the server).
func _on_round_phase_state(state: Dictionary) -> void:
	var tod := TIME_OF_DAY.sanitize(str(state.get("time_of_day", TIME_OF_DAY.DEFAULT)))
	if tod != _time_of_day_shown:
		var first_time := _time_of_day_shown.is_empty()
		_time_of_day_shown = tod
		if is_instance_valid(graphics):
			graphics.set_time_of_day(tod)
		# A new round names the time of day itself (_begin_next_round).
		if not first_time and int(state.get("round_no", 1)) <= _round_no_seen:
			_show_meme_toast("TIME OF DAY: %s" % TIME_OF_DAY.label(tod))
	var round_no := int(state.get("round_no", 1))
	var phase := str(state.get("phase", "playing"))
	if phase == "voting":
		_vote_state = state
		_vote_state_at_ms = Time.get_ticks_msec()
		_refresh_vote_panel()
	elif phase == "playing" and round_no > _round_no_seen:
		_round_no_seen = round_no
		_begin_next_round(round_no)
	_round_no_seen = maxi(_round_no_seen, round_no)


func _on_vote_pressed(option_index: int) -> void:
	_my_vote = option_index
	if is_instance_valid(network):
		network.request_cast_vote(option_index)
	_refresh_vote_panel()


func _refresh_vote_panel() -> void:
	if _vote_panel.is_empty() or not is_instance_valid(_vote_panel.get("root")):
		return
	var elapsed := float(Time.get_ticks_msec() - _vote_state_at_ms) / 1000.0
	VOTE_PANEL.update(_vote_panel, _vote_state.get("vote_options", []), _vote_state.get("vote_counts", []), _my_vote, float(_vote_state.get("vote_left", 0.0)) - elapsed, _map_name())


## The server started a new round: close the results, clear the old match and give the game back.
func _begin_next_round(round_no: int) -> void:
	_ignore_round_end_until_ms = Time.get_ticks_msec() + 1500
	_my_vote = -1
	_vote_state = {}
	_vote_panel = {}
	if is_instance_valid(_results_overlay):
		_results_overlay.queue_free()
	_results_overlay = null
	if not _round_finished:
		return
	_round_finished = false
	round_left = ROUND_SECONDS
	match_stats.clear()
	_last_objective_result = ""
	_objective = {}
	_streak_seen = 0
	hill_points_red = 0.0
	hill_points_blue = 0.0
	if is_instance_valid(spectate):
		spectate.end()
	if is_instance_valid(player):
		player.ui_blocked = false
	_restore_mouse_capture()
	_notice("ROUND %d  •  %s" % [round_no, TIME_OF_DAY.label(_time_of_day_shown)], NOTICE_CENTER.IMPORTANT)
	if is_instance_valid(_town):
		_town.round_start()


func _finish_round() -> void:
	if _round_finished:
		return
	_round_finished = true
	if is_instance_valid(spectate):
		spectate.end()
	_hide_scoreboard()
	var standings: Array[Dictionary] = []
	var team_totals := {"red": 0, "blue": 0}
	for stats in match_stats.values():
		var row := {
			"name": str(stats.name), "is_local": bool(stats.is_local), "kills": int(stats.get("kills", 0)),
			"deaths": int(stats.get("deaths", 0)), "score": int(stats.get("score", 0)),
			"team_id": str(stats.get("team_id", "")),
			"shots_fired": int(stats.get("shots_fired", 0)), "shots_hit": int(stats.get("shots_hit", 0)),
			"damage_dealt": float(stats.get("damage_dealt", 0.0)),
			"damage_received": float(stats.get("damage_received", 0.0))
		}
		standings.append(row)
		var team := str(row.team_id)
		if team_totals.has(team):
			team_totals[team] = int(team_totals[team]) + int(row.kills)
	standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.kills) == int(b.kills):
			return int(a.score) > int(b.score)
		return int(a.kills) > int(b.kills)
	)
	var mvp_rows := standings.duplicate()
	mvp_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.score) == int(b.score):
			return int(a.kills) > int(b.kills)
		return int(a.score) > int(b.score)
	)
	var tied: bool = standings.size() > 1 and standings[0].kills == standings[1].kills and standings[0].score == standings[1].score
	var winner_name := str(standings[0].name) if not standings.is_empty() else local_player_name
	var winner_kills := int(standings[0].kills) if not standings.is_empty() else 0
	var mvp_name := str(mvp_rows[0].name) if not mvp_rows.is_empty() else local_player_name
	var team_winner := ""
	if active_room_mode == "king_of_the_hill":
		team_totals.red = int(round(hill_points_red))
		team_totals.blue = int(round(hill_points_blue))
	if active_room_mode == "competitive":
		team_winner = COMPETITIVE_HUD.match_banner(_comp)
	elif active_room_mode == "demolition":
		team_winner = _last_objective_result if not _last_objective_result.is_empty() else "ROUND COMPLETE"
	elif active_room_mode in ["team_deathmatch", "king_of_the_hill"]:
		if int(team_totals.red) > int(team_totals.blue):
			team_winner = "RED TEAM WINS  •  %d - %d" % [int(team_totals.red), int(team_totals.blue)]
		elif int(team_totals.blue) > int(team_totals.red):
			team_winner = "BLUE TEAM WINS  •  %d - %d" % [int(team_totals.blue), int(team_totals.red)]
		else:
			team_winner = "TEAM DRAW  •  %d - %d" % [int(team_totals.red), int(team_totals.blue)]
	# Results are a modal screen: free the cursor, drop held touch buttons and hide
	# panels that would otherwise stay clickable behind the overlay.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_release_all_touch_actions()
	if is_instance_valid(player):
		player.ui_blocked = true
	for panel_node in [scoreboard_panel, arsenal_panel, emote_wheel]:
		if is_instance_valid(panel_node):
			panel_node.visible = false
	var local_stats: Dictionary = match_stats.get(LOCAL_MATCH_PLAYER, {})
	var shots := int(local_stats.get("shots_fired", 0))
	var hits := int(local_stats.get("shots_hit", 0))
	var accuracy := 100.0 * float(hits) / float(shots) if shots > 0 else 0.0
	var banner := ""
	var banner_color: Color = UI_THEME.ACCENT
	if is_instance_valid(_town):
		_town.round_end("red" if team_winner.begins_with("RED") else ("blue" if team_winner.begins_with("BLUE") else ""))
	if not team_winner.is_empty():
		banner = team_winner
		if team_winner.begins_with("RED"):
			banner_color = UI_THEME.TEAM_RED
		elif team_winner.begins_with("BLUE"):
			banner_color = UI_THEME.TEAM_BLUE
	elif tied:
		banner = "DRAW  •  %d KILLS" % winner_kills
	else:
		banner = "WINNER  %s  •  %d KILLS" % [winner_name, winner_kills]
	var team_line := ""
	if active_room_mode in ["team_deathmatch", "king_of_the_hill"]:
		team_line = ("RED CONTROL  %d SEC     •     BLUE CONTROL  %d SEC" if active_room_mode == "king_of_the_hill" else "RED TEAM  %d KILLS     •     BLUE TEAM  %d KILLS") % [int(team_totals.red), int(team_totals.blue)]
	var screen: Dictionary = RESULTS_SCREEN.build(hud_layer, {
		"title": "MATCH RESULTS", "banner": banner, "banner_color": banner_color, "mvp": mvp_name,
		"local": {
			"kills": int(local_stats.get("kills", 0)), "deaths": int(local_stats.get("deaths", 0)),
			"score": int(local_stats.get("score", 0)), "accuracy": accuracy, "hits": hits, "shots": shots,
			"damage": float(local_stats.get("damage_dealt", 0.0)), "received": float(local_stats.get("damage_received", 0.0)),
		},
		"standings": standings, "team_line": team_line,
	})
	var overlay: Control = screen.overlay
	_results_overlay = overlay
	overlay.theme = COMPETITIVE_THEME.create()
	if is_instance_valid(network) and network.is_authenticated:
		_vote_panel = VOTE_PANEL.build(screen.vote_slot, _on_vote_pressed)
		_refresh_vote_panel()
	var column: VBoxContainer = screen.column
	var result_reveal := create_tween()
	column.modulate.a = 0.0
	result_reveal.tween_property(column, "modulate:a", 1.0, 0.24)
	var earned_xp := maxi(0, int(local_stats.get("match_xp", round_match_xp)))
	var career_xp := progression.total_xp if is_instance_valid(progression) else earned_xp
	var previous_rank := _rank_for_total_xp(maxi(0, career_xp - earned_xp))
	var current_rank := _rank_for_total_xp(career_xp)
	_add_match_xp_card(screen.xp_slot, earned_xp, career_xp, previous_rank, current_rank)
	(screen.back_button as Button).pressed.connect(func(): get_tree().reload_current_scene())


func _rank_for_total_xp(total_xp: int) -> Dictionary:
	var current: Dictionary = RANK_THRESHOLDS[0]
	var next_rank: Dictionary = {}
	for index in range(RANK_THRESHOLDS.size()):
		var tier: Dictionary = RANK_THRESHOLDS[index]
		if total_xp >= int(tier.xp):
			current = tier
			next_rank = RANK_THRESHOLDS[index + 1] if index + 1 < RANK_THRESHOLDS.size() else {}
		else:
			break
	var floor_xp := int(current.xp)
	var ceiling_xp := int(next_rank.xp) if not next_rank.is_empty() else floor_xp
	var progress := 1.0 if next_rank.is_empty() else clampf(float(total_xp - floor_xp) / float(maxi(1, ceiling_xp - floor_xp)), 0.0, 1.0)
	return {"current":current, "next":next_rank, "progress":progress}

func _add_match_xp_card(parent: VBoxContainer, earned_xp: int, total_xp: int, previous_rank: Dictionary, current_rank: Dictionary) -> void:
	var rank: Dictionary = current_rank.current
	var before: Dictionary = previous_rank.current
	var ranked_up := str(before.id) != str(rank.id)
	var rank_color: Color = rank.color
	var card := PanelContainer.new()
	card.name = "MatchXpCard"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UI_THEME.XP.r, UI_THEME.XP.g, UI_THEME.XP.b, 0.10)
	style.border_color = rank_color if ranked_up else Color(UI_THEME.XP.r, UI_THEME.XP.g, UI_THEME.XP.b, 0.55)
	style.set_border_width_all(2 if ranked_up else 1)
	style.border_width_left = 4
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", style)
	parent.add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	card.add_child(stack)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 8)
	stack.add_child(head)
	head.add_child(UI_ICONS.make("xp", 22, rank_color if ranked_up else UI_THEME.XP))
	GAME_HUD.label(head, "RANK UP!" if ranked_up else "MATCH XP REWARD", UI_THEME.SIZE_M, rank_color if ranked_up else UI_THEME.XP, "bold")
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 10)
	stack.add_child(line)
	line.add_child(UI_ICONS.make("medal", 30, rank_color))
	GAME_HUD.label(line, str(rank.id).to_upper(), UI_THEME.SIZE_L, rank_color, "bold")
	GAME_HUD.label(line, "+%d XP" % earned_xp, UI_THEME.SIZE_L, UI_THEME.INK, "bold")
	GAME_HUD.label(stack, "%d TOTAL XP" % total_xp, UI_THEME.SIZE_S, UI_THEME.MUTED, "semibold", HORIZONTAL_ALIGNMENT_CENTER)
	var progress := ProgressBar.new()
	progress.min_value = 0.0
	progress.max_value = 100.0
	progress.value = float(current_rank.progress) * 100.0
	progress.show_percentage = false
	progress.custom_minimum_size.y = 10
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.02, 0.05, 0.08, 0.9)
	track.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = rank_color
	fill.set_corner_radius_all(3)
	progress.add_theme_stylebox_override("background", track)
	progress.add_theme_stylebox_override("fill", fill)
	stack.add_child(progress)
	if ranked_up:
		GAME_HUD.label(stack, "%s  →  %s" % [str(before.id).to_upper(), str(rank.id).to_upper()], UI_THEME.SIZE_S, UI_THEME.WARM, "bold", HORIZONTAL_ALIGNMENT_CENTER)
		card.pivot_offset = Vector2(150, 40)
		card.scale = Vector2(0.88, 0.88)
		card.modulate.a = 0.0
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(card, "scale", Vector2.ONE, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(card, "modulate:a", 1.0, 0.3)
	else:
		card.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_property(card, "modulate:a", 1.0, 0.25)

func _on_level_up(new_level: int, reward: String) -> void:
	if reward.is_empty() or reward == "NEW LEVEL":
		_show_meme_toast("LEVEL UP!  LEVEL %d" % new_level)
	else:
		_show_meme_toast("LEVEL UP!  LEVEL %d  •  UNLOCKED: %s" % [new_level, reward])
	_update_hud()

func _show_meme_toast(message: String) -> void:
	_notice(message, NOTICE_CENTER.INFO)


## One place for every short message: see notice_center.gd for how priority decides what shows.
func _notice(message: String, priority: int) -> void:
	if is_instance_valid(_notices):
		_notices.push(message, priority)


## The local player's own kill streak. Streaks of 3, 5, 7 and 10 are announced to the whole room by the
## server (_on_killstreak_received), so only the others are mentioned here.
func _on_local_streak(streak: int) -> void:
	if streak > _streak_seen and streak >= 2 and not streak in [3, 5, 7, 10]:
		_show_meme_toast("KILL STREAK  x%d" % streak)
	_streak_seen = streak


func _start_perf_probe() -> void:
	if not is_instance_valid(_perf_probe):
		_perf_probe = PERF_PROBE.new()
		_perf_probe.name = "PerfProbe"
		add_child(_perf_probe)
	_perf_probe.start(self)


func _on_graphics_selected(index: int) -> void:
	var options := ["AUTO", "LOW", "MEDIUM", "HIGH", "ULTRA"]
	graphics.set_quality(options[index])
	_show_meme_toast("GRAPHICS: %s  →  %s" % [graphics.quality_setting, graphics.resolved_quality])

func _refresh_graphics_materials(_new_quality: String = "") -> void:
	for i in range(arena_meshes.size()):
		if is_instance_valid(arena_meshes[i]):
			arena_meshes[i].material_override = graphics.make_material(arena_colors[i])
	if is_instance_valid(_town):
		_town.set_detail(float(graphics.settings().crowd))

func _on_collected(_points: int) -> void:
	_update_hud()

func _update_hud() -> void:
	if not is_instance_valid(player) or not is_instance_valid(score_label):
		return
	score_label.text = "%d" % player.score
	stamina_bar.set_value(player.stamina)
	_update_touch_button_states()
	# Out of breath: the bar turns red and shows where the sprint comes back (STAMINA lock, stamina_model.gd).
	stamina_bar.locked = player.stamina_model.exhausted
	stamina_bar.lock_marker = StaminaModel.RECOVER_AT / StaminaModel.MAX
	if is_instance_valid(health_bar):
		health_bar.set_value(player.health)
	if is_instance_valid(death_label):
		death_label.visible = player.is_dead
		death_label.text = "K.O.  •  RESPAWNING IN %d" % ceili(player.respawn_left) if player.is_dead else ""
	var event_line := ""
	if not active_event.is_empty():
		event_line = "%s  %02d" % [EVENT_NAMES.get(active_event, active_event), ceili(event_left)]
		var event_texture := UI_ICONS.texture(UI_ICONS.event_name(active_event))
		if event_texture != null:
			event_icon.texture = event_texture
	if is_instance_valid(round_label):
		var seconds := ceili(_active_bomb_fuse if _active_bomb_fuse >= 0.0 else round_left)
		round_label.text = "%02d:%02d" % [int(seconds / 60), seconds % 60]
	# Warm-up and countdown take over the clock plate; there is no round or objective yet.
	var waiting: Array[String] = _match_start.clock_lines(Time.get_ticks_msec())
	if not waiting.is_empty():
		round_label.text = waiting[0]
		event_line = waiting[1]
		if is_instance_valid(objective_label):
			objective_label.visible = false
	else:
		_refresh_objective()
	event_icon.visible = waiting.is_empty() and not active_event.is_empty()
	event_label.text = event_line
	event_label.visible = not event_line.is_empty()
	if status_label:
		status_label.text = "LOW GRAVITY ACTIVE" if active_event == "LOW_GRAVITY" else _callout_text()
		status_label.add_theme_color_override("font_color", UI_THEME.MUTED if active_event == "LOW_GRAVITY" else _callout_color)
	if is_instance_valid(grenade_button):
		var online: bool = is_instance_valid(network) and network.is_authenticated
		grenade_button.disabled = not online
		var remaining := GRENADE_COOLDOWN_MS - (Time.get_ticks_msec() - _grenade_used_ms)
		grenade_button.cooldown = clampf(float(remaining) / float(GRENADE_COOLDOWN_MS), 0.0, 1.0) if online else 0.0
	if is_instance_valid(_touch_use_button):
		var usable := _can_use_objective() and waiting.is_empty()
		if _touch_use_button.visible != usable:
			_touch_use_button.visible = usable
			if not usable:
				# Hidden under a finger: no release event arrives, so let go here.
				Input.action_release("objective_interact")
				if _touch_use_button.has_method("release"):
					_touch_use_button.call("release")
	if is_instance_valid(_touch_drop_button):
		var can_drop := _local_carries_core() and waiting.is_empty() and not bool(_objective.get("planted", false))
		if _touch_drop_button.visible != can_drop:
			_touch_drop_button.visible = can_drop
			if not can_drop:
				Input.action_release("objective_drop")
				if _touch_drop_button.has_method("release"):
					_touch_drop_button.call("release")
	if is_instance_valid(lobby_button):
		lobby_button.badge = UI_THEME.OK if is_instance_valid(network) and network.is_authenticated else UI_THEME.WARM
