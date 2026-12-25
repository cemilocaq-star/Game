extends Node
## Server-authoritative OxenWar networking.
## Client sends input only. Server authenticates Supabase sessions, simulates physics,
## owns room membership, score, event timers and round state.

signal player_state_received(peer_id: int, state: Dictionary)
signal player_disconnected(peer_id: int)
signal connection_status_changed(message: String)
signal authentication_changed(authenticated: bool, message: String)
signal local_state_received(state: Dictionary)
signal room_state_changed(state: Dictionary)
signal invite_received(owner_name: String, room_code: String)
signal blaster_fx_received(shooter_peer_id: int, origin: Vector3, endpoint: Vector3, weapon_id: String)
signal pellet_fx_received(shooter_peer_id: int, origin: Vector3, endpoints: PackedVector3Array, weapon_id: String)
signal grenade_spawn_received(grenade_id: int, origin: Vector3, velocity: Vector3)
signal grenade_exploded_received(grenade_id: int, position: Vector3)
signal kill_feed_received(killer_name: String, victim_name: String, weapon_name: String)
signal report_result_received(ok: bool, message: String)
## The server answered a skin selection with the part it accepted (weapon id -> skin id).
signal skins_confirmed(accepted: Dictionary)
signal killstreak_received(player_name: String, streak: int, bonus: int)

const PORT := 2456
## Bumped whenever a change makes old clients and servers unable to play together; shown by GET /status.
const PROTOCOL_VERSION := 1
const STATUS_WRITE_SECONDS := 5.0
const MAX_CLIENTS := 32
const ROOM_CAPACITY := 8
const SNAPSHOT_INTERVAL := 0.033 # 30 snapshots/s (was 20): smoother interpolation, still cheap with partial snapshots
const INPUT_SEND_MS := 33
# XP is granted by the server only. match_xp is what gets saved at the end of the match (clamped to 50000 on save).
const XP_PER_KILL := 25
const XP_STREAK_STEP := 5 # extra XP per kill-streak step beyond the first kill
const XP_STREAK_MAX_STEPS := 5
const XP_ROUND_PARTICIPATION := 20
const XP_ROUND_WIN := 100
const XP_MATCH_CAP := 50000
const FULL_STATE_EVERY := 10 # every Nth snapshot carries the slow fields (names, colours, xp...); the rest only the fast ones
const NET_SYNC := preload("res://scripts/net_sync.gd")
const BOMB_CARRY := preload("res://scripts/objective/bomb_carry.gd")
const WEAPON_FEEL := preload("res://scripts/weapon_feel.gd")
const ROOM_GRACE_SECONDS := 30.0
const ROUND_SECONDS := 300.0
const MEME_EVENTS := preload("res://scripts/meme_events.gd")
const EVENT_INTERVAL := 30.0
const EVENT_DURATION := 12.0
const SUPABASE_URL := "https://lznnfwhlsquiitkhjzlc.supabase.co"
const SUPABASE_KEY := "sb_publishable_z7UuZtF9NQwox1Ae0droQA_mxpD-P7L"
const SERVER_PLAYER_SCRIPT := preload("res://scripts/oxenwar_server_player.gd")
const LAN_DISCOVERY := preload("res://scripts/lan_discovery.gd")
const EMOTE_CATALOG := preload("res://scripts/emote_catalog.gd")
## Open servers accept guests: a display name is the whole identity, nothing is saved to an account.
const GUEST_TICKET_PREFIX := "GUEST-"
const GUEST_USER_PREFIX := "guest-"
## An open server started from the game ("host a room on this PC") closes itself after this long without players.
const OPEN_IDLE_QUIT_SECONDS := 600.0
const NET_GUARD := preload("res://scripts/net_guard.gd")
const WEAPON_SKINS := preload("res://scripts/weapon_skins.gd")
const MAP_VOTE := preload("res://scripts/map_vote.gd")
const TIME_OF_DAY := preload("res://scripts/time_of_day.gd")
const PLAYER_REPORTS := preload("res://scripts/player_reports.gd")
## A connection that has not signed in after this long is dropped, so idle sockets cannot fill the 32 slots.
const AUTH_TIMEOUT_SECONDS := 20.0
## Creating or entering a room builds a physics world; one such action per peer per this many ms.
const ROOM_ACTION_MIN_MS := 400
const INVITE_MIN_MS := 1500
## Rooms one server will run at once (each owns a physics world). Joining an existing room is always allowed.
const MAX_ROOMS := 64
const MAX_ROOM_CODE_LENGTH := 12
const GRENADE_PHYSICS := preload("res://scripts/grenade_physics.gd")
const ARENA_LAYOUT := preload("res://scripts/arena_layout.gd")
const SPAWN_SELECTOR := preload("res://scripts/spawn_selector.gd")
const EVENTS := ["DUCK_PARADE", "PINK_SKY", "CONFETTI_STORM", "LOW_GRAVITY", "BONK_MODE", "NPC_MODE", "DUCK_EXE", "METEOR_SHOWER", "ICE_WORLD", "FREEZE_FRAME", "DOUBLE_XP", "OX_STAMPEDE"]
## Server-side weapon numbers (damage, cooldown, range, pellets): the catalog is the single source of truth.
const WEAPON_CATALOG := preload("res://scripts/weapon_catalog.gd")
const WEAPON_STATS := WEAPON_CATALOG.WEAPONS
const COMPETITIVE_MATCH := preload("res://scripts/competitive_match.gd")
const PRE_MATCH := preload("res://scripts/pre_match.gd")

var is_dedicated_server := false
## Tunable so tests can use short limits; production uses the constants above.
## How long the vote between two rounds lasts. Tests shorten it.
var vote_seconds := MAP_VOTE.VOTE_SECONDS
var auth_timeout_seconds := AUTH_TIMEOUT_SECONDS
var max_rooms := MAX_ROOMS
var _guard_auth = NET_GUARD.AuthTracker.new()
var _guard_rate = NET_GUARD.RateLimiter.new()
var _auth_check_accumulator := 0.0
## Open server: no Supabase account, secret or ticket is needed; guests join with a name and a room code.
var open_mode := false
## Server: new rooms start in warm-up and count down to the match (scripts/pre_match.gd).
## Off until `start_server`, so rule tests that build rooms by hand play at once.
var prematch_enabled := false
var _lan_responder: RefCounted
var _idle_quit_after := 0.0
var _idle_seconds := 0.0
var _is_guest := false
var _guest_name := ""
var is_authenticated := false
## Client: this player's id on the server (to find itself in a room's member list).
var local_user_id := ""
var local_player: Node3D
var local_player_name := "Player"
var local_player_color := Color("#27D7E7")
var _access_token := ""
var _game_ticket := ""
var _ticket_request_in_progress := false
var _last_send_ms := 0
var _pending_jump := false
var _pending_slide := false
var _pending_dash := false
var _snapshot_accumulator := 0.0
var _input_seq := 0
var _seq_times: Dictionary = {} # client: input sequence -> send time (ms)
var _local_history = NET_SYNC.PositionHistory.new() # client: where the predicted player was, per frame
var _rtt_ms := 0.0
var _peer_ping: Dictionary = {} # peer id -> round trip the player reported (ms), scoreboard only
var _ping_left := 0.0
var _client_state_cache: Dictionary = {} # client: peer id -> last merged state (partial snapshots)
var _client_cache_room := ""
var _last_input_seq: Dictionary = {} # server: peer id -> newest input sequence
var _pos_history: Dictionary = {} # server: peer id -> PositionHistory (lag compensation)
var _server_players: Dictionary = {} # peer id -> CharacterBody3D
var _last_input_ms: Dictionary = {}
var _last_blaster_ms: Dictionary = {}
## Per-peer bloom state, rolled on the server so the client cannot choose its own spread.
var _shot_trackers: Dictionary = {}
var _last_grenade_ms: Dictionary = {}
var _next_grenade_id := 1
var _client_peer_ids: Dictionary = {}
var _peer_users: Dictionary = {} # peer id -> Supabase user id
var _user_peers: Dictionary = {} # Supabase user id -> peer id
var _profiles: Dictionary = {}
var _session_tokens: Dictionary = {} # server memory only; never persisted/logged
var _player_joined_at_ms: Dictionary = {} # server monotonic join times
var _rooms: Dictionary = {} # room code -> room state
var _user_rooms: Dictionary = {} # user id -> room code
var _sessions: Dictionary = {} # user id -> reconnect reservation
var _rng := RandomNumberGenerator.new()
var _reconnect_timer: Timer
var _reconnect_attempts := 0
var _last_room_code := ""
var _last_host := ""
var _server_secret := ""
# Server directory: the dedicated server announces its public address and room codes to Supabase so
# clients can find it automatically (START) or find the server of a room code (JOIN).
var _directory_host := ""
var _directory_timer := 0.0
var _directory_signature := ""
var _directory_busy := false
var _directory_warned := false
var _directory_attempted := false
var _directory_failures := 0

func start_server(open_server: bool = false) -> bool:
	is_dedicated_server = true
	_rng.randomize()
	prematch_enabled = _default_prematch_enabled()
	open_mode = open_server or OS.get_environment("OXENWAR_OPEN_MODE").strip_edges() == "1"
	_server_secret = OS.get_environment("OXENWAR_SERVER_SECRET").strip_edges()
	if _server_secret.is_empty() and not open_mode:
		push_error("OXENWAR_SERVER_SECRET is required; refusing to start dedicated server.")
		return false

	var transport := OS.get_environment("OXENWAR_TRANSPORT").strip_edges().to_lower()
	var peer: MultiplayerPeer
	var error: Error = OK
	if transport == "websocket":
		# Hosted web platforms terminate TLS at their edge and forward WebSocket
		# upgrades to the container's injected PORT. Clients connect with wss://.
		# Render's public HTTP port is handled by the lightweight health/WebSocket
		# tunnel in server/render_entrypoint.py. Godot listens on a private port.
		var websocket_port := int(OS.get_environment("OXENWAR_PORT"))
		if websocket_port <= 0:
			websocket_port = int(OS.get_environment("PORT"))
		if websocket_port <= 0:
			websocket_port = 8081
		# server/render_entrypoint.py sets OXENWAR_BIND=127.0.0.1 so only the proxy can reach this listener (the
		# hosting platform probes every open port; a plain HTTP probe makes Godot log an error every second).
		var bind_address := OS.get_environment("OXENWAR_BIND").strip_edges()
		if bind_address.is_empty():
			bind_address = "0.0.0.0"
		var websocket_peer := WebSocketMultiplayerPeer.new()
		error = websocket_peer.create_server(websocket_port, bind_address)
		if error != OK:
			push_error("OxenWar server could not bind WebSocket port %d: %s" % [websocket_port, error_string(error)])
			return false
		peer = websocket_peer
		print("OxenWar authoritative server listening on WebSocket port %d" % websocket_port)
		if bind_address != "0.0.0.0":
			print("OxenWar WebSocket listener is bound to %s only" % bind_address)
	else:
		var enet_peer := ENetMultiplayerPeer.new()
		error = enet_peer.create_server(PORT, MAX_CLIENTS)
		if error != OK:
			push_error("OxenWar server could not bind UDP %d: %s" % [PORT, error_string(error)])
			return false
		peer = enet_peer
		print("OxenWar authoritative server listening on UDP %d" % PORT)

	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if open_mode:
		print("OxenWar open mode: guests may join with a name and a room code, no account needed")
		if transport != "websocket":
			_start_lan_responder()
		if OS.get_cmdline_user_args().has("--idle-quit"):
			_idle_quit_after = OPEN_IDLE_QUIT_SECONDS
	_forget_stale_drain_request()
	# Without a secret there is no way to talk to the Supabase directory or save results.
	if not _server_secret.is_empty():
		_directory_host = _detect_public_host()
		if _directory_host.is_empty():
			push_warning("OXENWAR_PUBLIC_HOST is not set and no hosting platform was detected: this server will not appear in the automatic server list.")
		else:
			print("OxenWar server directory address: %s" % _directory_host)
	return true

## What GET /status shows (server/render_entrypoint.py serves the file below). No room codes, user ids or names:
## private rooms stay private, and the endpoint is public.
static func build_status(player_count: int, max_players: int, rooms: Dictionary, uptime_seconds: int, open_server: bool, draining: bool = false) -> Dictionary:
	var by_phase := {}
	var by_mode := {}
	var in_rooms := 0
	for code in rooms:
		var room: Dictionary = rooms[code]
		var phase := str(room.get("phase", "playing"))
		var mode := str(room.get("mode", "ffa"))
		by_phase[phase] = int(by_phase.get(phase, 0)) + 1
		by_mode[mode] = int(by_mode.get(mode, 0)) + 1
		in_rooms += (room.get("members", {}) as Dictionary).size()
	return {
		"status": "draining" if draining else "ok", "service": "oxenwar", "protocol": PROTOCOL_VERSION,
		"players": player_count, "players_in_rooms": in_rooms, "max_players": max_players, "free_slots": maxi(0, max_players - player_count),
		"rooms": rooms.size(), "rooms_by_phase": by_phase, "rooms_by_mode": by_mode,
		"uptime_seconds": uptime_seconds, "open_mode": open_server,
		"written_at": int(Time.get_unix_time_from_system()),
	}

var _status_timer := STATUS_WRITE_SECONDS
var _status_path := ""

# --- Planned shutdown (a redeploy) -------------------------------------------------------------------------
# Rooms live in memory, so a restart ends every match. The hosting entrypoint writes OXENWAR_DRAIN_FILE (the
# number of seconds to wait) when it receives SIGTERM. The server then refuses new rooms and joins, tells every
# connected player how long is left, publishes status "draining" and quits cleanly: players get a warning and a
# reason instead of a silent disconnect, and new players are sent to the next server instead of a dying one.
const DRAIN_DEFAULT_SECONDS := 10.0
const DRAIN_MAX_SECONDS := 60.0
const DRAIN_POLL_SECONDS := 0.5
const DRAIN_REFUSAL := "Server is restarting, try again in a minute"
var _draining := false
var _drain_left := 0.0
var _drain_poll := 0.0
var _drain_final_notice_sent := false
var _drain_path := ""

func is_draining() -> bool:
	return _draining

## Starts the planned shutdown. Safe to call twice.
func begin_drain(seconds: float) -> void:
	if _draining:
		return
	_draining = true
	_drain_left = clampf(seconds, 1.0, DRAIN_MAX_SECONDS)
	_drain_final_notice_sent = false
	_status_timer = STATUS_WRITE_SECONDS # publish "draining" with the next frame
	print("OxenWar server draining: new rooms and joins are refused, quitting in %d seconds" % int(ceil(_drain_left)))
	_server_notify_everyone("Server is restarting in %d seconds, this match will end" % int(ceil(_drain_left)))

static func drain_file_path() -> String:
	var path := OS.get_environment("OXENWAR_DRAIN_FILE").strip_edges()
	return path if not path.is_empty() else "/tmp/oxenwar_drain"

## A drain request is meant for the server process that was running when it was written. One left over from
## an earlier process must not stop a new server as soon as it starts.
func _forget_stale_drain_request() -> void:
	_drain_path = drain_file_path()
	if FileAccess.file_exists(_drain_path):
		DirAccess.remove_absolute(_drain_path)

func _server_notify_everyone(message: String) -> void:
	for peer_id in _peer_users.keys():
		rpc_id(int(peer_id), "_client_room_error", message)

func _server_process_drain(delta: float) -> void:
	if not _draining:
		_drain_poll += delta
		if _drain_poll < DRAIN_POLL_SECONDS:
			return
		_drain_poll = 0.0
		if _drain_path.is_empty():
			_drain_path = drain_file_path()
		if not FileAccess.file_exists(_drain_path):
			return
		var text := FileAccess.get_file_as_string(_drain_path).strip_edges()
		begin_drain(text.to_float() if text.is_valid_float() else DRAIN_DEFAULT_SECONDS)
		return
	_drain_left -= delta
	if _drain_left <= 3.0 and not _drain_final_notice_sent and not _peer_users.is_empty():
		_drain_final_notice_sent = true
		_server_notify_everyone("Server is restarting in %d seconds" % maxi(1, int(ceil(_drain_left))))
	# Nobody left to warn (or the time is up): stop now instead of waiting out the clock.
	if _drain_left <= 0.0 or (_peer_users.is_empty() and _server_players.is_empty() and _status_timer < STATUS_WRITE_SECONDS):
		print("OxenWar server drained, quitting")
		get_tree().quit(0)

## True (and the player is told why) while the server is draining.
func _server_refuse_while_draining(peer_id: int) -> bool:
	if not _draining:
		return false
	rpc_id(peer_id, "_client_room_error", DRAIN_REFUSAL)
	return true

func _server_write_status(delta: float) -> void:
	_status_timer += delta
	if _status_timer < STATUS_WRITE_SECONDS:
		return
	_status_timer = 0.0
	if _status_path.is_empty():
		_status_path = OS.get_environment("OXENWAR_STATUS_FILE").strip_edges()
		if _status_path.is_empty():
			_status_path = "/tmp/oxenwar_status.json"
	var status := build_status(_server_players.size(), MAX_CLIENTS, _rooms, int(Time.get_ticks_msec() / 1000.0), open_mode, _draining)
	var file := FileAccess.open(_status_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(status))
		file.close()

## OXENWAR_PREMATCH=0 turns warm-up and countdown off (matches start the moment a player enters).
func _default_prematch_enabled() -> bool:
	return OS.get_environment("OXENWAR_PREMATCH").strip_edges() != "0"

func _start_lan_responder() -> void:
	_lan_responder = LAN_DISCOVERY.Responder.new()
	var error: Error = _lan_responder.start()
	if error != OK:
		push_warning("OxenWar LAN discovery could not bind UDP %d (%s); another server may already be running on this device." % [LAN_DISCOVERY.PORT, error_string(error)])
		_lan_responder = null
	else:
		print("OxenWar LAN discovery listening on UDP %d" % LAN_DISCOVERY.PORT)

func _poll_lan_responder() -> void:
	if _lan_responder != null:
		var codes: Array = []
		for code in _rooms.keys():
			codes.append(str(code))
		_lan_responder.poll({"port": PORT, "players": _server_players.size(), "max": MAX_CLIENTS, "rooms": codes})

func _check_idle_quit(delta: float) -> void:
	if _idle_quit_after <= 0.0:
		return
	if _server_players.is_empty() and _rooms.is_empty():
		_idle_seconds += delta
		if _idle_seconds >= _idle_quit_after:
			print("OxenWar open server closing after %d idle seconds" % int(_idle_quit_after))
			get_tree().quit()
	else:
		_idle_seconds = 0.0

func connect_to_server(host: String, access_token: String) -> void:
	_is_guest = false
	_access_token = access_token
	_last_host = host.strip_edges()
	_reconnect_attempts = 0
	_request_ticket_and_connect()

## Joins an open server with only a display name. No account, no Supabase.
func connect_as_guest(host: String, display_name: String) -> void:
	_is_guest = true
	_guest_name = _clean_guest_name(display_name)
	_access_token = ""
	_last_host = host.strip_edges()
	_reconnect_attempts = 0
	_request_ticket_and_connect()

func is_guest_connection() -> bool:
	return _is_guest

func current_host() -> String:
	return _last_host

static func _clean_guest_name(value: String) -> String:
	var cleaned := ""
	for index in range(value.length()):
		var character := value.substr(index, 1)
		if character != "-" and character.unicode_at(0) >= 32:
			cleaned += character
	cleaned = cleaned.strip_edges().substr(0, 20)
	return cleaned if not cleaned.is_empty() else "Guest"

func _request_ticket_and_connect() -> void:
	if is_dedicated_server or _ticket_request_in_progress:
		return
	if _is_guest:
		if _last_host.is_empty():
			connection_status_changed.emit("No server found.")
			return
		_game_ticket = GUEST_TICKET_PREFIX + _guest_name
		_connect_now()
		return
	if _last_host.is_empty() or _access_token.is_empty():
		connection_status_changed.emit("Sign in and enter a server address.")
		return
	_ticket_request_in_progress = true
	var headers := PackedStringArray([
		"apikey: " + SUPABASE_KEY,
		"Authorization: Bearer " + _access_token,
		"Content-Type: application/json"
	])
	var ticket_response := await _http_json(HTTPClient.METHOD_POST,
		SUPABASE_URL + "/functions/v1/oxenwar-server-sync", headers, {"action": "issue_ticket"})
	_ticket_request_in_progress = false
	if not ticket_response.get("ok", false):
		connection_status_changed.emit("Secure game ticket request failed (HTTP %d)" % int(ticket_response.get("status", 0)))
		_schedule_reconnect()
		return
	var ticket_data: Dictionary = ticket_response.get("data", {})
	_game_ticket = str(ticket_data.get("ticket", ""))
	if _game_ticket.is_empty():
		connection_status_changed.emit("Supabase did not issue a game ticket")
		_schedule_reconnect()
		return
	_connect_now()

func _connect_now() -> void:
	if _last_host.is_empty() or _game_ticket.is_empty():
		connection_status_changed.emit("Secure game ticket is missing.")
		return
	var peer: MultiplayerPeer
	var error: Error = OK
	var websocket_url := _last_host.begins_with("ws://") or _last_host.begins_with("wss://")
	if websocket_url:
		var websocket_peer := WebSocketMultiplayerPeer.new()
		error = websocket_peer.create_client(_last_host)
		peer = websocket_peer
	else:
		var enet_peer := ENetMultiplayerPeer.new()
		var enet_host := _last_host
		var enet_port := PORT
		if _last_host.count(":") == 1:
			enet_host = _last_host.get_slice(":", 0)
			enet_port = int(_last_host.get_slice(":", 1))
		error = enet_peer.create_client(enet_host, enet_port)
		peer = enet_peer
	if error != OK:
		connection_status_changed.emit("Connection failed: " + error_string(error))
		_schedule_reconnect()
		return
	multiplayer.multiplayer_peer = peer
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)
	connection_status_changed.emit("Connecting securely to " + _last_host if _last_host.begins_with("wss://") else ("Connecting to " + _last_host if websocket_url or _last_host.count(":") == 1 else "Connecting to " + _last_host + ":" + str(PORT)))

func update_access_token(token: String) -> void:
	if not token.is_empty():
		_access_token = token

func set_local_player(player: Node3D, display_name: String, color: Color) -> void:
	local_player = player
	local_player_name = display_name.substr(0, 24)
	local_player_color = color

func request_create_room(private_room: bool = true, mode: String = "ffa", map_index: int = 4) -> void:
	if is_authenticated and not is_dedicated_server:
		rpc_id(1, "_server_create_room", private_room, _sanitize_mode(mode), ARENA_LAYOUT.sanitize_map(map_index))

func request_quick_match(mode: String = "ffa", map_index: int = 4) -> void:
	if is_authenticated and not is_dedicated_server:
		rpc_id(1, "_server_quick_match", _sanitize_mode(mode), ARENA_LAYOUT.sanitize_map(map_index))

func _sanitize_mode(mode: String) -> String:
	if mode == "team_deathmatch" or mode == "king_of_the_hill" or mode == "demolition" or mode == "competitive":
		return mode
	return "ffa"

## Modes with a plant / defuse objective (the single-round Bomb Rush and the round-based competitive match).
static func is_objective_mode(mode: String) -> bool:
	return mode == "demolition" or mode == "competitive"

## True when this room is a round-based competitive match and its rules (not the plain round clock) decide
## what players may do.
static func is_competitive_room(room: Dictionary) -> bool:
	return room.has("match")

## Fire, grenades and the bomb are only allowed in the phases the match says (a frozen or finished round
## is quiet). Rooms of every other mode always allow them.
static func room_combat_allowed(room: Dictionary) -> bool:
	# The shared countdown before a match is quiet; warm-up is not.
	if room.has("prematch") and str(room["prematch"].stage) == PRE_MATCH.STAGE_COUNTDOWN:
		return false
	return not room.has("match") or bool(room["match"].combat_allowed())

## True while a room is still in warm-up or counting down: nothing that happens there is scored.
static func room_in_prematch(room: Dictionary) -> bool:
	return room.has("prematch") and not bool(room["prematch"].is_live())

## True when leaving the room now must save nothing: a warm-up before anything was played. A warm-up that
## interrupted a competitive match ("carry_stats") still holds that match's numbers.
static func room_unscored(room: Dictionary) -> bool:
	return room_in_prematch(room) and not bool(room.get("carry_stats", false))

## Client: the map is built and prepared, the player can be shown the match.
func request_match_loaded() -> void:
	if is_authenticated and not is_dedicated_server:
		rpc_id(1, "_server_match_loaded")

## Client: "I am ready" (or taking it back) in warm-up.
func request_match_ready(ready: bool) -> void:
	if is_authenticated and not is_dedicated_server:
		rpc_id(1, "_server_match_ready", ready)

@rpc("any_peer", "call_remote", "reliable")
func _server_match_loaded() -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var user_id := str(_peer_users.get(peer_id, ""))
	var room_code := str(_user_rooms.get(user_id, ""))
	if user_id.is_empty() or not _rooms.has(room_code) or not _rooms[room_code].has("prematch"):
		return
	if not _rooms[room_code].prematch.set_loaded(user_id):
		return
	_end_loading_protection(peer_id)
	_broadcast_room_state(room_code)

@rpc("any_peer", "call_remote", "reliable")
func _server_match_ready(ready: bool) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var user_id := str(_peer_users.get(peer_id, ""))
	var room_code := str(_user_rooms.get(user_id, ""))
	if user_id.is_empty() or not _rooms.has(room_code) or not _rooms[room_code].has("prematch") or not _allow_action(peer_id, "ready", 250):
		return
	if _rooms[room_code].prematch.set_ready(user_id, ready):
		_broadcast_room_state(room_code)

## Somebody who joined a running match keeps no more than the normal protection once they can see it.
func _end_loading_protection(peer_id: int) -> void:
	if _server_players.has(peer_id):
		var player = _server_players[peer_id]
		player.spawn_protect_left = minf(float(player.spawn_protect_left), SERVER_PLAYER_SCRIPT.SPAWN_PROTECTION_SECONDS)

func _is_loading(room: Dictionary, peer_id: int) -> bool:
	return room.has("prematch") and bool(room["prematch"].is_loading(str(_peer_users.get(peer_id, ""))))

## Report another player of the room (a peer id from the scoreboard) for one of PLAYER_REPORTS.REASONS.
func request_report_player(target_peer: int, reason: String) -> void:
	if is_authenticated and not is_dedicated_server and target_peer > 0 and PLAYER_REPORTS.is_valid_reason(reason):
		rpc_id(1, "_server_report_player", target_peer, reason)

@rpc("any_peer", "call_remote", "reliable")
func _server_report_player(target_peer: int, reason: String) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id):
		return
	var user_id := str(_peer_users[peer_id])
	var room_code := str(_user_rooms.get(user_id, ""))
	if room_code.is_empty() or not _rooms.has(room_code):
		rpc_id(peer_id, "_client_report_result", false, "Join a match to report a player")
		return
	var room: Dictionary = _rooms[room_code]
	var target_in_room := false
	var target_user := ""
	for member_uid in room.members.keys():
		if int(room.members[member_uid]) == target_peer and target_peer > 0:
			target_in_room = true
			target_user = str(member_uid)
	if not room.has("reports"):
		room["reports"] = PLAYER_REPORTS.Ledger.new()
	var verdict: Dictionary = room.reports.submit(peer_id, target_peer, reason, Time.get_ticks_msec(), target_in_room)
	if not bool(verdict.ok):
		rpc_id(peer_id, "_client_report_result", false, str(verdict.error))
		return
	var record: Dictionary = PLAYER_REPORTS.record(
		"" if _is_guest_user(user_id) else user_id, "" if _is_guest_user(target_user) else target_user,
		str(_profiles.get(user_id, {}).get("display_name", "Player")), str(_profiles.get(target_user, {}).get("display_name", "Player")),
		reason, room_code, str(room.get("mode", "ffa")), int(Time.get_unix_time_from_system()))
	print("OXENWAR_REPORT ", JSON.stringify(record), " distinct=", int(verdict.distinct), " review=", bool(verdict.review))
	rpc_id(peer_id, "_client_report_result", true, "Report sent. Thank you.")
	_store_report(record, int(verdict.distinct), bool(verdict.review))

## Keeps the report for review. Without the secret (open or local servers) the log line above is the record.
func _store_report(record: Dictionary, distinct: int, needs_review: bool) -> void:
	if _server_secret.is_empty():
		return
	var payload := record.duplicate()
	payload["action"] = "report_player"
	payload["distinct_reporters"] = clampi(distinct, 1, 64)
	payload["needs_review"] = needs_review
	var headers := PackedStringArray(["apikey: " + SUPABASE_KEY, "Content-Type: application/json", "x-oxenwar-server-secret: " + _server_secret])
	var result := await _http_json(HTTPClient.METHOD_POST, SUPABASE_URL + "/functions/v1/oxenwar-server-sync", headers, payload)
	if not result.get("ok", false):
		push_warning("OxenWar report was logged but not stored (HTTP %d)" % int(result.get("status", 0)))

@rpc("authority", "call_remote", "reliable")
func _client_report_result(ok: bool, message: String) -> void:
	if not multiplayer.is_server():
		report_result_received.emit(ok, message)

func request_emote(emote_id: String) -> void:
	if is_authenticated and not is_dedicated_server and (emote_id.is_empty() or EMOTE_CATALOG.is_valid(emote_id)):
		rpc_id(1, "_server_set_emote", emote_id)

@rpc("any_peer", "call_remote", "reliable")
func _server_set_emote(emote_id: String) -> void:
	if not multiplayer.is_server() or (not emote_id.is_empty() and not EMOTE_CATALOG.is_valid(emote_id)):
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id) or not _server_players.has(peer_id):
		return
	var user_id := str(_peer_users[peer_id])
	var room_code := str(_user_rooms.get(user_id, ""))
	if room_code.is_empty() or not _rooms.has(room_code) or bool(_rooms[room_code].get("round_finished", false)):
		return
	_server_players[peer_id].emote_id = emote_id

func request_objective_interact() -> void:
	if is_authenticated and not is_dedicated_server:
		rpc_id(1, "_server_objective_interact")

@rpc("any_peer", "call_remote", "reliable")
func _server_objective_interact() -> void:
	if not multiplayer.is_server():
		return
	_objective_interact_for(multiplayer.get_remote_sender_id())

## The rules of one interact request (plant / defuse / pick up); the RPC above only supplies the sender.
func _objective_interact_for(peer_id: int) -> void:
	if not _peer_users.has(peer_id) or not _server_players.has(peer_id):
		return
	var user_id := str(_peer_users[peer_id])
	var room_code := str(_user_rooms.get(user_id, ""))
	if room_code.is_empty() or not _rooms.has(room_code):
		return
	var room: Dictionary = _rooms[room_code]
	if not is_objective_mode(str(room.get("mode", ""))) or bool(room.get("round_finished", false)) or room_in_prematch(room):
		return
	if room.has("match") and str(room["match"].phase) != COMPETITIVE_MATCH.PHASE_LIVE:
		return
	var actor = _server_players[peer_id]
	if actor.is_dead:
		return
	var team := str(actor.team_id)
	if bool(room.get("bomb_planted", false)):
		var planted_position: Vector3 = room.get("bomb_position", Vector3.ZERO)
		if team != "blue" or actor.global_position.distance_to(planted_position) > 3.0:
			return
		room.objective_action = "defuse"
	else:
		if team != BOMB_CARRY.ATTACKER_TEAM:
			return
		# A dropped core is picked up with the same key; only the carrier can start a plant.
		if BOMB_CARRY.is_dropped(room):
			if BOMB_CARRY.try_pickup(room, _server_players, peer_id):
				_rooms[room_code] = room
			return
		if not BOMB_CARRY.may_plant(room, peer_id):
			return
		var site_map := int(room.get("map_index", 0))
		var site_a: Vector3 = ARENA_LAYOUT.objective_site(site_map, "A") + Vector3(0.0, 1.5, 0.0)
		var site_b: Vector3 = ARENA_LAYOUT.objective_site(site_map, "B") + Vector3(0.0, 1.5, 0.0)
		var dist_a: float = actor.global_position.distance_to(site_a)
		var dist_b: float = actor.global_position.distance_to(site_b)
		if minf(dist_a, dist_b) > 3.0:
			return
		room.objective_action = "plant_a" if dist_a <= dist_b else "plant_b"
	room.objective_interactor = peer_id
	room.objective_progress = 0.0
	_rooms[room_code] = room

func request_objective_drop() -> void:
	if is_authenticated and not is_dedicated_server:
		rpc_id(1, "_server_objective_drop")

## The carrier puts the Energy Core down where they stand (the same rules as the pick-up: server only decides).
@rpc("any_peer", "call_remote", "reliable")
func _server_objective_drop() -> void:
	if not multiplayer.is_server():
		return
	_objective_drop_for(multiplayer.get_remote_sender_id())

func _objective_drop_for(peer_id: int) -> void:
	if not _peer_users.has(peer_id) or not _server_players.has(peer_id):
		return
	var room_code := str(_user_rooms.get(str(_peer_users[peer_id]), ""))
	if room_code.is_empty() or not _rooms.has(room_code):
		return
	var room: Dictionary = _rooms[room_code]
	if not is_objective_mode(str(room.get("mode", ""))) or bool(room.get("round_finished", false)) or room_in_prematch(room):
		return
	if room.has("match") and str(room["match"].phase) != COMPETITIVE_MATCH.PHASE_LIVE:
		return
	if BOMB_CARRY.try_drop(room, _server_players, peer_id):
		room.objective_interactor = 0
		room.objective_action = ""
		room.objective_progress = 0.0
		_rooms[room_code] = room

func _server_step_objective(room_code: String, room: Dictionary, delta: float) -> Dictionary:
	if not is_objective_mode(str(room.get("mode", ""))) or bool(room.get("round_finished", false)):
		return room
	BOMB_CARRY.step(room, _server_players)
	var red_alive := 0
	var blue_alive := 0
	var red_total := 0
	var blue_total := 0
	for member_uid in room.members.keys():
		var member_peer := int(room.members[member_uid])
		if member_peer <= 0 or not _server_players.has(member_peer):
			continue
		var member = _server_players[member_peer]
		if str(member.team_id) == "red":
			red_total += 1
			if not member.is_dead:
				red_alive += 1
		elif str(member.team_id) == "blue":
			blue_total += 1
			if not member.is_dead:
				blue_alive += 1
	if red_total > 0 and blue_total > 0 and red_alive == 0 and str(room.get("objective_winner_team", "")).is_empty():
		room.objective_winner_team = "blue"
		room.objective_result = "ATTACKERS ELIMINATED"
		room.round_left = 0.0
		return room
	if red_total > 0 and blue_total > 0 and blue_alive == 0 and not bool(room.get("bomb_planted", false)):
		room.objective_winner_team = "red"
		room.objective_result = "DEFENDERS ELIMINATED"
		room.round_left = 0.0
		return room
	if bool(room.get("bomb_planted", false)):
		room.bomb_fuse = maxf(0.0, float(room.get("bomb_fuse", 0.0)) - delta)
		if float(room.bomb_fuse) <= 0.0:
			room.objective_winner_team = "red"
			room.bomb_planted = false
			room.objective_result = "CORE DETONATED"
			room.round_left = 0.0
			return room
	var peer_id := int(room.get("objective_interactor", 0))
	var action := str(room.get("objective_action", ""))
	if peer_id <= 0 or action.is_empty() or not _server_players.has(peer_id):
		room.objective_progress = 0.0
		return room
	var actor = _server_players[peer_id]
	if actor.is_dead:
		room.objective_interactor = 0
		room.objective_action = ""
		room.objective_progress = 0.0
		return room
	var valid := false
	if action == "defuse":
		var planted_position: Vector3 = room.get("bomb_position", Vector3.ZERO)
		valid = bool(room.get("bomb_planted", false)) and str(actor.team_id) == "blue" and actor.global_position.distance_to(planted_position) <= 3.0
	else:
		var site: Vector3 = ARENA_LAYOUT.objective_site(int(room.get("map_index", 0)), "A" if action == "plant_a" else "B") + Vector3(0.0, 1.5, 0.0)
		valid = not bool(room.get("bomb_planted", false)) and str(actor.team_id) == "red" and actor.global_position.distance_to(site) <= 3.0 and BOMB_CARRY.may_plant(room, peer_id)
	if not valid:
		room.objective_interactor = 0
		room.objective_action = ""
		room.objective_progress = 0.0
		return room
	room.objective_progress = float(room.get("objective_progress", 0.0)) + delta
	if float(room.objective_progress) >= 3.0:
		if action == "defuse":
			room.objective_winner_team = "blue"
			room.bomb_planted = false
			room.objective_result = "ENERGY CORE DEFUSED"
			room.round_left = 0.0
		else:
			room.bomb_planted = true
			room.bomb_site = "A" if action == "plant_a" else "B"
			room.bomb_position = ARENA_LAYOUT.objective_site(int(room.get("map_index", 0)), str(room.bomb_site)) + Vector3(0.0, 1.5, 0.0)
			room.bomb_fuse = 35.0
			room.objective_result = "ENERGY CORE PLANTED • SITE " + str(room.bomb_site)
		room.objective_interactor = 0
		room.objective_action = ""
		room.objective_progress = 0.0
	return room

func request_grenade_throw(direction: Vector3) -> void:
	if is_authenticated and not is_dedicated_server and direction.length() > 0.9:
		rpc_id(1, "_server_throw_grenade", direction.normalized())

func request_join_room(code: String) -> void:
	if is_authenticated and not is_dedicated_server:
		rpc_id(1, "_server_join_room", code.strip_edges().to_upper())

func request_leave_room() -> void:
	if is_authenticated and not is_dedicated_server:
		rpc_id(1, "_server_leave_room")

func request_invite_friend(friend_user_id: String) -> void:
	if is_authenticated and not is_dedicated_server and not friend_user_id.is_empty():
		rpc_id(1, "_server_invite_friend", friend_user_id)

## Tells the server which skin goes on which weapon; other players see them on your weapon.
func request_set_skins(skins: Dictionary) -> void:
	if is_authenticated and not is_dedicated_server:
		rpc_id(1, "_server_set_skins", skins)

@rpc("any_peer", "call_remote", "reliable")
func _server_set_skins(skins: Variant) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id) or not _server_players.has(peer_id) or not _allow_action(peer_id, "skins", 300):
		return
	var player = _server_players[peer_id]
	var accepted: Dictionary = WEAPON_SKINS.clean_selection(skins, WEAPON_CATALOG.ORDER, int(player.xp))
	player.skins = accepted
	rpc_id(peer_id, "_client_skins_confirmed", accepted)

@rpc("authority", "call_remote", "reliable")
func _client_skins_confirmed(accepted: Dictionary) -> void:
	if not multiplayer.is_server():
		skins_confirmed.emit(accepted)

func request_select_weapon(weapon_id: String) -> void:
	if is_authenticated and not is_dedicated_server and WEAPON_STATS.has(weapon_id):
		rpc_id(1, "_server_select_weapon", weapon_id)

## `aim_direction` is where the crosshair points. The server adds the spread itself.
func request_blaster_fire(weapon_id: String, aim_direction: Vector3, aiming: bool = false) -> void:
	if is_authenticated and not is_dedicated_server and WEAPON_STATS.has(weapon_id) and aim_direction.length() > 0.9:
		rpc_id(1, "_server_blaster_fire", weapon_id, aim_direction.normalized(), view_delay_ms(), aiming)

func _process(delta: float) -> void:
	if is_dedicated_server:
		_server_process_rooms(delta)
		_server_drop_unauthenticated(delta)
		_server_process_drain(delta)
		_server_process_directory(delta)
		_server_write_status(delta)
		_poll_lan_responder()
		_check_idle_quit(delta)
		return
	if not is_authenticated or local_player == null or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	var controls_blocked: bool = ("ui_blocked" in local_player and bool(local_player.get("ui_blocked"))) or bool(local_player.get("is_dead"))
	_pending_jump = (_pending_jump or Input.is_action_just_pressed("jump")) and not controls_blocked
	_pending_slide = (_pending_slide or Input.is_action_just_pressed("slide")) and not controls_blocked
	_pending_dash = (_pending_dash or Input.is_action_just_pressed("dash")) and not controls_blocked
	var now := Time.get_ticks_msec()
	_local_history.record(now, local_player.global_position)
	_ping_left -= delta
	if _ping_left <= 0.0:
		_ping_left = 1.0
		rpc_id(1, "_server_ping", now, int(_rtt_ms))
	if now - _last_send_ms < INPUT_SEND_MS:
		return
	_last_send_ms = now
	var move := Vector2.ZERO if controls_blocked else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var sprint := Input.is_action_pressed("sprint") and not controls_blocked
	_input_seq += 1
	_seq_times[_input_seq] = now
	_seq_times.erase(_input_seq - 120)
	rpc_id(1, "_server_submit_input", move, local_player.rotation.y, _pending_jump, sprint, _pending_slide, _pending_dash, _input_seq, float(local_player.get("pitch")))
	_pending_jump = false
	_pending_slide = false
	_pending_dash = false

## Delay the shooter's screen was behind the server: half the round trip plus the interpolation delay.
func view_delay_ms() -> int:
	return NET_SYNC.rewind_ms(_rtt_ms)

func round_trip_ms() -> float:
	return _rtt_ms

@rpc("any_peer", "call_remote", "unreliable")
func _server_ping(client_ms: int, reported_rtt_ms: int = 0) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	# The round trip the player measured, for the scoreboard only (never used for hit decisions).
	_peer_ping[sender] = clampi(reported_rtt_ms, 0, 999)
	rpc_id(sender, "_client_pong", client_ms)

@rpc("authority", "call_remote", "unreliable")
func _client_pong(client_ms: int) -> void:
	if multiplayer.is_server():
		return
	var sample := float(maxi(0, Time.get_ticks_msec() - client_ms))
	_rtt_ms = sample if _rtt_ms <= 0.0 else lerpf(_rtt_ms, sample, 0.3)

## Client-side reconciliation: the local player predicts its own movement, so the (older) server
## position is compared with where the client was at that same input. Only real disagreement is
## corrected, and smoothly; the camera yaw always stays under the player's control.
func reconcile_local_player(state: Dictionary) -> void:
	if not is_instance_valid(local_player):
		return
	var server_position: Variant = state.get("position")
	if not (server_position is Vector3):
		return
	var seq := int(state.get("input_seq", 0))
	var age_ms := clampi(int(state.get("input_age_ms", 0)), 0, 200)
	var reference: Variant = null
	if seq > 0 and _seq_times.has(seq):
		reference = _local_history.position_at(int(_seq_times[seq]) + age_ms)
	if reference == null:
		reference = local_player.global_position
	var result: Dictionary = NET_SYNC.reconcile(server_position, reference, local_player.global_position, bool(state.get("dead", false)))
	var action := str(result.get("action", "none"))
	if action == "none":
		return
	local_player.global_position = result.get("position", local_player.global_position)
	if action == "snap":
		_local_history = NET_SYNC.PositionHistory.new()
		if "velocity" in local_player:
			local_player.velocity = Vector3.ZERO
		# Local look stays responsive across position corrections.

func _on_connected_to_server() -> void:
	_reconnect_attempts = 0
	connection_status_changed.emit("Connected • joining as guest" if _is_guest else "Connected • verifying Supabase account")
	rpc_id(1, "_server_authenticate", _game_ticket)

func _on_connection_failed() -> void:
	is_authenticated = false
	authentication_changed.emit(false, "Server connection failed")
	connection_status_changed.emit("Connection failed; retrying...")
	_schedule_reconnect()

func _on_server_disconnected() -> void:
	is_authenticated = false
	authentication_changed.emit(false, "Server disconnected")
	connection_status_changed.emit("Server disconnected; reconnecting...")
	_clear_client_room()
	_schedule_reconnect()

func _clear_client_room() -> void:
	for peer_id in _client_peer_ids.keys():
		_forget_client_peer(int(peer_id))
	_client_state_cache.clear()
	_client_cache_room = ""
	_local_history = NET_SYNC.PositionHistory.new()
	_seq_times.clear()
	_pending_jump = false
	_pending_slide = false
	_pending_dash = false


func _forget_client_peer(peer_id: int) -> void:
	_client_state_cache.erase(peer_id)
	if _client_peer_ids.erase(peer_id):
		player_disconnected.emit(peer_id)


func _schedule_reconnect() -> void:
	if is_dedicated_server or (_access_token.is_empty() and not _is_guest) or _last_host.is_empty():
		return
	if _reconnect_timer == null:
		_reconnect_timer = Timer.new()
		_reconnect_timer.one_shot = true
		add_child(_reconnect_timer)
		_reconnect_timer.timeout.connect(_request_ticket_and_connect)
	if _reconnect_timer.is_stopped():
		_reconnect_attempts += 1
		_reconnect_timer.wait_time = minf(15.0, 1.5 * pow(1.6, minf(_reconnect_attempts, 5)))
		_reconnect_timer.start()

func _on_peer_connected(peer_id: int) -> void:
	if multiplayer.get_peers().size() > MAX_CLIENTS:
		push_warning("OxenWar connection limit reached; rejecting peer %d." % peer_id)
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)
		return
	_guard_auth.connected(peer_id, Time.get_ticks_msec())
	print("OxenWar incoming peer: ", peer_id)

## Once a second: disconnect peers that connected but never signed in.
func _server_drop_unauthenticated(delta: float) -> void:
	_auth_check_accumulator += delta
	if _auth_check_accumulator < 1.0:
		return
	_auth_check_accumulator = 0.0
	for peer_id in _guard_auth.overdue(Time.get_ticks_msec(), int(auth_timeout_seconds * 1000.0)):
		print("OxenWar dropping peer %d: not signed in after %d s" % [peer_id, int(auth_timeout_seconds)])
		_guard_auth.forget(peer_id)
		_peer_ping.erase(peer_id)
		if multiplayer.multiplayer_peer != null and multiplayer.get_peers().has(peer_id):
			multiplayer.multiplayer_peer.disconnect_peer(peer_id)

func _peer_is_connected(peer_id: int) -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.get_peers().has(peer_id)

## Rate limit for actions that cost the server real work. Tells the player when it says no.
func _allow_action(peer_id: int, action: String, min_ms: int) -> bool:
	if _guard_rate.allow(peer_id, action, Time.get_ticks_msec(), min_ms):
		return true
	rpc_id(peer_id, "_client_room_error", "Too many requests, wait a moment")
	return false

func _on_peer_disconnected(peer_id: int) -> void:
	_guard_auth.forget(peer_id)
	_peer_ping.erase(peer_id)
	_guard_rate.forget(peer_id)
	var user_id := str(_peer_users.get(peer_id, ""))
	if user_id.is_empty():
		return
	if _user_peers.has(user_id) and int(_user_peers[user_id]) != peer_id:
		if _server_players.has(peer_id):
			_server_players[peer_id].queue_free()
			_server_players.erase(peer_id)
		_peer_users.erase(peer_id)
		_last_input_ms.erase(peer_id)
		_last_input_seq.erase(peer_id)
		_pos_history.erase(peer_id)
		_last_blaster_ms.erase(peer_id)
		_last_grenade_ms.erase(peer_id)
		_shot_trackers.erase(peer_id)
		return
	var room_code := str(_user_rooms.get(user_id, ""))
	if not room_code.is_empty() and _rooms.has(room_code):
		var room: Dictionary = _rooms[room_code]
		room.members[user_id] = 0
		if room.has("prematch"):
			room.prematch.remove_player(user_id)
		_rooms[room_code] = room
		_sessions[user_id] = {
			"room_code": room_code,
			"expires": Time.get_ticks_msec() + int(ROOM_GRACE_SECONDS * 1000.0),
			"position": _server_players[peer_id].global_position if _server_players.has(peer_id) else Vector3(0, 1.5, 6),
			"score": int(_server_players[peer_id].score) if _server_players.has(peer_id) else 0,
			"xp": int(_server_players[peer_id].xp) if _server_players.has(peer_id) else 0,
			"match_xp": int(_server_players[peer_id].match_xp) if _server_players.has(peer_id) else 0,
			"collections": _server_players[peer_id].collection_counts.duplicate(true) if _server_players.has(peer_id) else {},
			"health": float(_server_players[peer_id].health) if _server_players.has(peer_id) else 100.0,
			"dead": bool(_server_players[peer_id].is_dead) if _server_players.has(peer_id) else false,
			"respawn_left": float(_server_players[peer_id].respawn_left) if _server_players.has(peer_id) else 0.0,
			"kills": int(_server_players[peer_id].kills) if _server_players.has(peer_id) else 0,
			"deaths": int(_server_players[peer_id].deaths) if _server_players.has(peer_id) else 0,
			"equipped_weapon_id": str(_server_players[peer_id].equipped_weapon_id) if _server_players.has(peer_id) else WEAPON_CATALOG.DEFAULT_ID,
			"money": int(_server_players[peer_id].money) if _server_players.has(peer_id) else 0,
			"owned_weapons": _server_players[peer_id].owned_weapons.duplicate() if _server_players.has(peer_id) else {},
			"team_id": str(_server_players[peer_id].team_id) if _server_players.has(peer_id) else "",
			"kill_streak": int(_server_players[peer_id].kill_streak) if _server_players.has(peer_id) else 0,
			"best_kill_streak": int(_server_players[peer_id].best_kill_streak) if _server_players.has(peer_id) else 0,
			"stamina": float(_server_players[peer_id].stamina) if _server_players.has(peer_id) else 100.0,
			"exhausted": bool(_server_players[peer_id].stamina_model.exhausted) if _server_players.has(peer_id) else false,
			"damage_received": float(_server_players[peer_id].damage_received) if _server_players.has(peer_id) else 0.0,
			"secret_404_found": bool(_server_players[peer_id].secret_404_found) if _server_players.has(peer_id) else false,
			"emote_id": str(_server_players[peer_id].emote_id) if _server_players.has(peer_id) else "",
			"is_swimming": bool(_server_players[peer_id].is_swimming) if _server_players.has(peer_id) else false,
			"blaster_mastery_xp": int(_server_players[peer_id].blaster_mastery_xp) if _server_players.has(peer_id) else 0,
			"grenade_mastery_xp": int(_server_players[peer_id].grenade_mastery_xp) if _server_players.has(peer_id) else 0,
			"damage_dealt": float(_server_players[peer_id].damage_dealt) if _server_players.has(peer_id) else 0.0,
			"shots_fired": int(_server_players[peer_id].shots_fired) if _server_players.has(peer_id) else 0,
			"shots_hit": int(_server_players[peer_id].shots_hit) if _server_players.has(peer_id) else 0,
			"playtime_seconds": maxi(0, int((Time.get_ticks_msec() - int(_player_joined_at_ms.get(user_id, Time.get_ticks_msec()))) / 1000)),
			"outcome": str(_server_players[peer_id].match_outcome) if _server_players.has(peer_id) else "abandoned",
			"session_token": str(_session_tokens.get(user_id, "")),
			"already_persisted": room_unscored(room) or bool(room.get("persisted", {}).has(user_id)) or bool(room.get("persisting", {}).has(user_id))
		}
		if _server_players.has(peer_id):
			_server_players[peer_id].queue_free()
		_server_players.erase(peer_id)
	else:
		if _server_players.has(peer_id):
			_server_players[peer_id].queue_free()
			_server_players.erase(peer_id)
	_peer_users.erase(peer_id)
	_last_input_ms.erase(peer_id)
	_last_input_seq.erase(peer_id)
	_pos_history.erase(peer_id)
	_last_blaster_ms.erase(peer_id)
	_last_grenade_ms.erase(peer_id)
	_shot_trackers.erase(peer_id)
	if int(_user_peers.get(user_id, 0)) == peer_id:
		_user_peers.erase(user_id)
		_session_tokens.erase(user_id)
		_profiles.erase(user_id)
		_player_joined_at_ms.erase(user_id)
	_broadcast_room_state(room_code)
	print("OxenWar peer disconnected: ", peer_id)

@rpc("any_peer", "call_remote", "reliable")
func _server_authenticate(ticket: String) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if _peer_users.has(peer_id):
		rpc_id(peer_id, "_client_auth_result", false, "Already signed in on this connection")
		return
	var attempt: String = _guard_auth.begin(peer_id, Time.get_ticks_msec())
	if attempt == NET_GUARD.AuthTracker.TOO_MANY:
		print("OxenWar dropping peer %d: too many sign-in attempts" % peer_id)
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)
		return
	if attempt != NET_GUARD.AuthTracker.OK:
		rpc_id(peer_id, "_client_auth_result", false, "Sign-in already in progress")
		return
	var identity: Dictionary
	if ticket.begins_with(GUEST_TICKET_PREFIX):
		if not open_mode:
			_guard_auth.failed(peer_id)
			rpc_id(peer_id, "_client_auth_result", false, "This server needs an account. Sign in, or pick an open server.")
			return
		identity = _guest_identity(ticket.trim_prefix(GUEST_TICKET_PREFIX))
	elif ticket.length() < 40 or ticket.length() > 8192:
		_guard_auth.failed(peer_id)
		rpc_id(peer_id, "_client_auth_result", false, "Invalid game ticket")
		return
	else:
		identity = await _redeem_game_ticket(ticket)
	# The ticket check can take seconds. If the player left meanwhile, creating them now would leave a
	# player body and an "already connected" lock behind that nothing ever cleans up.
	if not _peer_is_connected(peer_id):
		_guard_auth.forget(peer_id)
		return
	if not identity.get("ok", false):
		_guard_auth.failed(peer_id)
		rpc_id(peer_id, "_client_auth_result", false, "Game ticket invalid, expired or already used")
		return
	var user_id := str(identity.get("user_id", ""))
	if user_id.is_empty():
		_guard_auth.failed(peer_id)
		rpc_id(peer_id, "_client_auth_result", false, "Ticket has no player identity")
		return
	if _user_peers.has(user_id) and int(_user_peers[user_id]) != peer_id:
		_guard_auth.failed(peer_id)
		rpc_id(peer_id, "_client_auth_result", false, "This account is already connected")
		return
	var profile: Dictionary = identity.get("profile", {})
	_peer_users[peer_id] = user_id
	_user_peers[user_id] = peer_id
	_profiles[user_id] = profile
	_session_tokens[user_id] = str(identity.get("session_token", ""))
	var player = _create_server_player(peer_id, profile, identity.get("stats", {}))
	var restored: Dictionary = _sessions.get(user_id, {})
	var restored_room := str(restored.get("room_code", ""))
	var restored_room_active := _rooms.has(restored_room) and not bool(_rooms[restored_room].get("round_finished", false))
	var can_restore := not restored.is_empty() and int(restored.get("expires", 0)) >= Time.get_ticks_msec() and restored_room_active
	if can_restore:
		player.global_position = restored.get("position", Vector3(0, 1.5, 6))
		player.score = int(restored.get("score", 0))
		player.xp = int(restored.get("xp", player.xp))
		player.match_xp = int(restored.get("match_xp", 0))
		player.collection_counts = restored.get("collections", {})
		player.health = clampf(float(restored.get("health", 100.0)), 0.0, 100.0)
		player.is_dead = bool(restored.get("dead", false))
		player.respawn_left = maxf(0.0, float(restored.get("respawn_left", 0.0)))
		player.kills = int(restored.get("kills", 0))
		player.deaths = int(restored.get("deaths", 0))
		player.blaster_mastery_xp = int(restored.get("blaster_mastery_xp", 0))
		player.grenade_mastery_xp = int(restored.get("grenade_mastery_xp", 0))
		player.equipped_weapon_id = str(restored.get("equipped_weapon_id", WEAPON_CATALOG.DEFAULT_ID))
		player.money = clampi(int(restored.get("money", 0)), 0, COMPETITIVE_MATCH.MONEY_CAP)
		var restored_owned: Dictionary = restored.get("owned_weapons", {})
		for owned_id in restored_owned.keys():
			if WEAPON_STATS.has(str(owned_id)):
				player.owned_weapons[str(owned_id)] = true
		var restored_team := str(restored.get("team_id", ""))
		player.team_id = restored_team if restored_team in ["red", "blue"] else ""
		player.kill_streak = maxi(0, int(restored.get("kill_streak", 0)))
		player.best_kill_streak = maxi(player.kill_streak, int(restored.get("best_kill_streak", 0)))
		player.stamina = clampf(float(restored.get("stamina", 100.0)), 0.0, 100.0)
		player.stamina_model.exhausted = bool(restored.get("exhausted", false)) or player.stamina <= 0.0
		player.damage_received = maxf(0.0, float(restored.get("damage_received", 0.0)))
		player.secret_404_found = bool(restored.get("secret_404_found", false))
		var restored_emote := str(restored.get("emote_id", ""))
		player.emote_id = EMOTE_CATALOG.sanitize(restored_emote)
		player.is_swimming = bool(restored.get("is_swimming", false))
		player.damage_dealt = float(restored.get("damage_dealt", 0.0))
		player.shots_fired = int(restored.get("shots_fired", 0))
		player.shots_hit = int(restored.get("shots_hit", 0))
		player.match_outcome = str(restored.get("outcome", "abandoned"))
		_player_joined_at_ms[user_id] = Time.get_ticks_msec() - int(restored.get("playtime_seconds", 0)) * 1000
		var room: Dictionary = _rooms[restored_room]
		room.members[user_id] = peer_id
		player.apply_event(str(room.event_id))
		if room.has("prematch"):
			room.prematch.add_player(user_id)
			player.movement_locked = _prematch_locks_movement(room)
		if room.has("match"):
			player.movement_locked = bool(room.match.movement_locked())
			player.owned_weapons[WEAPON_CATALOG.FREE_ID] = true
		_rooms[restored_room] = room
		_user_rooms[user_id] = restored_room
		_last_room_code = restored_room
		_move_player_to_room_world(peer_id, restored_room)
		_broadcast_room_state(restored_room)
	elif not restored.is_empty():
		await _persist_session_result(user_id, restored)
		if not _peer_is_connected(peer_id):
			return # the disconnect handler already cleaned this player up
		_server_remove_from_room(user_id)
	_sessions.erase(user_id)
	_guard_auth.succeeded(peer_id)
	# The client sends its selected lobby action after receiving this result.
	# Do not auto-create a quick-match room here: that would race CREATE/JOIN
	# and persist a false "abandoned" match before the player has entered one.
	rpc_id(peer_id, "_client_auth_result", true, "Authenticated", user_id, str(profile.get("display_name", "Player")), str(profile.get("avatar_color_id", "color_cyan")), can_restore)

## Identity of a guest on an open server: a random id (so two guests never collide), the chosen name, no stats.
func _guest_identity(raw_name: String) -> Dictionary:
	var suffix := ""
	for i in range(10):
		suffix += "abcdefghijklmnopqrstuvwxyz0123456789".substr(_rng.randi_range(0, 35), 1)
	var colors := ["color_cyan", "color_violet", "color_orange", "color_lime"]
	return {
		"ok": true, "user_id": GUEST_USER_PREFIX + suffix,
		"profile": {"display_name": _clean_guest_name(raw_name), "avatar_color_id": colors[_rng.randi_range(0, colors.size() - 1)]},
		"stats": {}, "session_token": ""
	}

func _is_guest_user(user_id: String) -> bool:
	return user_id.begins_with(GUEST_USER_PREFIX)

func _redeem_game_ticket(ticket: String) -> Dictionary:
	if _server_secret.is_empty():
		return {"ok": false}
	var headers := PackedStringArray([
		"apikey: " + SUPABASE_KEY,
		"Content-Type: application/json",
		"x-oxenwar-server-secret: " + _server_secret
	])
	var response := await _http_json(HTTPClient.METHOD_POST,
		SUPABASE_URL + "/functions/v1/oxenwar-server-sync", headers,
		{"action": "redeem_ticket", "ticket": ticket})
	if not response.get("ok", false):
		return {"ok": false}
	var data: Dictionary = response.get("data", {})
	if not data.get("ok", false) or str(data.get("session_token", "")).is_empty():
		return {"ok": false}
	return data

func _http_json(method: int, url: String, headers: PackedStringArray, payload: Variant = null) -> Dictionary:
	# Automated tests run real dedicated servers with throwaway secrets: they must not call the live project.
	if OS.get_environment("OXENWAR_OFFLINE") == "1" and url.begins_with(SUPABASE_URL):
		return {"ok": false, "status": 0, "data": {}}
	var request := HTTPRequest.new()
	request.timeout = 12.0
	add_child(request)
	var body := "" if payload == null else JSON.stringify(payload)
	var error := request.request(url, headers, method, body)
	if error != OK:
		request.queue_free()
		return {"ok": false, "status": 0}
	var response: Array = await request.request_completed
	request.queue_free()
	var status := int(response[1])
	var raw := (response[3] as PackedByteArray).get_string_from_utf8()
	var parsed: Variant = {}
	if not raw.is_empty():
		var json := JSON.new()
		if json.parse(raw) == OK:
			parsed = json.data
	return {"ok": status >= 200 and status < 300, "status": status, "data": parsed}

func _create_server_player(peer_id: int, profile: Dictionary, stats: Dictionary = {}):
	var player = SERVER_PLAYER_SCRIPT.new()
	player.name = "ServerPlayer_%d" % peer_id
	player.position = Vector3(0, 1.5, 6)
	player.xp = int(stats.get("total_xp", 0))
	var spawn_offset := Vector3(float(_server_players.size() % 4) * 1.6 - 2.4, 0, float(_server_players.size() / 4) * 1.6)
	player.position += spawn_offset
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	collider.shape = capsule
	collider.position.y = 0.9
	player.add_child(collider)
	player.collision_layer = 2
	player.collision_mask = 1
	add_child(player)
	_server_players[peer_id] = player
	return player

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _server_submit_input(move: Vector2, yaw: float, jump: bool, sprint: bool, slide: bool, dash: bool, seq: int = 0, pitch: float = 0.0) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id) or not _server_players.has(peer_id):
		return
	var now := Time.get_ticks_msec()
	if seq > 0 and seq <= int(_last_input_seq.get(peer_id, 0)):
		return
	if now - int(_last_input_ms.get(peer_id, 0)) < 15:
		return
	if not is_finite(move.x) or not is_finite(move.y) or not is_finite(yaw):
		return
	_last_input_ms[peer_id] = now
	_last_input_seq[peer_id] = maxi(int(_last_input_seq.get(peer_id, 0)), seq)
	var user_id := str(_peer_users[peer_id])
	var room_code := str(_user_rooms.get(user_id, ""))
	if room_code.is_empty() or not _rooms.has(room_code) or bool(_rooms[room_code].get("round_finished", false)):
		return
	var player = _server_players[peer_id]
	if player.is_dead:
		return
	player.input_vector = move.limit_length(1.0) * (-1.0 if str(room_code) != "" and str(_rooms[room_code].event_id) == "REVERSE_PANIC" else 1.0)
	player.look_yaw = wrapf(yaw, -PI, PI)
	# Only used so other players see where this one aims; clamped to the camera limits, and a
	# non-finite value (a bad client) leaves the previous pitch in place.
	if is_finite(pitch):
		player.look_pitch = clampf(pitch, deg_to_rad(-82.0), deg_to_rad(82.0))
	player.jump_requested = player.jump_requested or jump
	player.sprinting = sprint
	player.slide_requested = player.slide_requested or slide
	player.dash_requested = player.dash_requested or dash

func request_reload(weapon_id: String) -> void:
	if is_authenticated and not is_dedicated_server and WEAPON_STATS.has(weapon_id):
		rpc_id(1, "_server_reload_weapon", weapon_id)


@rpc("any_peer", "call_remote", "reliable")
func _server_reload_weapon(weapon_id: String) -> void:
	if not multiplayer.is_server() or not WEAPON_STATS.has(weapon_id):
		return
	var peer := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer) or not _server_players.has(peer):
		return
	var code := str(_user_rooms.get(str(_peer_users[peer]), ""))
	if not _rooms.has(code) or bool(_rooms[code].get("round_finished", false)):
		return
	var body = _server_players[peer]
	var now := Time.get_ticks_msec()
	if body.is_dead or body.equipped_weapon_id != weapon_id or now < body.reload_until_ms:
		return
	body.emote_id = "" # reloading ends an emote
	var duration: float = WEAPON_CATALOG.reload_seconds(weapon_id)
	body.reload_until_ms = now + int(duration * 1000.0)


@rpc("any_peer", "call_remote", "reliable")
func _server_select_weapon(weapon_id: String) -> void:
	if not multiplayer.is_server() or not WEAPON_STATS.has(weapon_id):
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id) or not _server_players.has(peer_id):
		return
	var player = _server_players[peer_id]
	if player.is_dead:
		return
	player.emote_id = "" # taking out a weapon ends an emote
	# Round-based competitive rooms only let a player hold what they own (the free pistol or a purchase).
	var select_room: Dictionary = _rooms.get(str(_user_rooms.get(str(_peer_users[peer_id]), "")), {})
	if select_room.has("match") and not player.owned_weapons.has(weapon_id):
		return
	if player.equipped_weapon_id != weapon_id:
		player.reload_until_ms = 0
	player.equipped_weapon_id = weapon_id

## Ask the server to buy a weapon (round-based competitive rooms, freeze time or warm-up only).
func request_buy_weapon(weapon_id: String) -> void:
	if is_authenticated and not is_dedicated_server and WEAPON_STATS.has(weapon_id):
		rpc_id(1, "_server_buy_weapon", weapon_id)

@rpc("any_peer", "call_remote", "reliable")
func _server_buy_weapon(weapon_id: String) -> void:
	if not multiplayer.is_server() or not WEAPON_STATS.has(weapon_id):
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id) or not _server_players.has(peer_id) or not _allow_action(peer_id, "buy", 120):
		return
	var room_code := str(_user_rooms.get(str(_peer_users[peer_id]), ""))
	if not _rooms.has(room_code):
		return
	var reason := _comp_try_buy(_rooms[room_code], _server_players[peer_id], weapon_id)
	if not reason.is_empty():
		rpc_id(peer_id, "_client_room_error", reason)

## The whole purchase rule, apart from the network: returns "" when `player` bought `weapon_id` (it is paid,
## owned and equipped), otherwise the reason it was refused.
func _comp_try_buy(room: Dictionary, player, weapon_id: String) -> String:
	if not room.has("match"):
		return "Buying is only available in COMPETITIVE matches"
	var round_state = room.match
	if not round_state.can_buy():
		return "You can only buy during freeze time"
	if player.is_dead:
		return "You cannot buy while dead"
	if not WEAPON_STATS.has(weapon_id):
		return "Unknown weapon"
	if player.owned_weapons.has(weapon_id):
		player.equipped_weapon_id = weapon_id
		player.reload_until_ms = 0
		return ""
	var price := WEAPON_CATALOG.price(weapon_id)
	if not COMPETITIVE_MATCH.can_afford(int(player.money), price):
		return "Not enough money (%d needed)" % price
	player.money = COMPETITIVE_MATCH.add_money(int(player.money), -price)
	player.owned_weapons[weapon_id] = true
	player.equipped_weapon_id = weapon_id
	player.reload_until_ms = 0
	if str(round_state.phase) == COMPETITIVE_MATCH.PHASE_WARMUP:
		player.money = COMPETITIVE_MATCH.MONEY_CAP # warm-up is for trying everything
	return ""

func _lag_position(peer_id: int, rewind_ms: int, fallback: Vector3) -> Vector3:
	var history = _pos_history.get(peer_id)
	if history == null or rewind_ms <= 0:
		return fallback
	var past: Variant = history.position_at(Time.get_ticks_msec() - rewind_ms)
	return past if past is Vector3 else fallback

func _lag_height(peer_id: int, rewind_ms: int, fallback: float) -> float:
	var history = _pos_history.get(peer_id)
	if history == null or rewind_ms <= 0:
		return fallback
	return history.height_at(Time.get_ticks_msec() - rewind_ms, fallback)

func _record_position_history(now_ms: int) -> void:
	for peer_id in _server_players.keys():
		var tracked = _server_players[peer_id]
		if not is_instance_valid(tracked):
			continue
		if not _pos_history.has(peer_id):
			_pos_history[peer_id] = NET_SYNC.PositionHistory.new()
		_pos_history[peer_id].record(now_ms, tracked.global_position, NET_SYNC.PLAYER_HEIGHT_SLIDING if bool(tracked.get("sliding_active")) else NET_SYNC.PLAYER_HEIGHT)

static func view_forward(yaw: float) -> Vector3:
	# Matches the player's -Z camera axis after the authoritative yaw rotation.
	return Basis(Vector3.UP, yaw) * Vector3.FORWARD

@rpc("any_peer", "call_remote", "unreliable")
func _server_blaster_fire(weapon_id: String, direction: Vector3, view_delay_ms: int = 0, aiming: bool = false) -> void:
	if not WEAPON_STATS.has(weapon_id):
		return
	if not multiplayer.is_server() or not is_finite(direction.x) or not is_finite(direction.y) or not is_finite(direction.z) or direction.length() < 0.9 or direction.length() > 1.1:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id) or not _server_players.has(peer_id):
		return
	var now := Time.get_ticks_msec()
	var weapon: Dictionary = WEAPON_STATS[weapon_id]
	if now - int(_last_blaster_ms.get(peer_id, 0)) < int(weapon.cooldown_ms):
		return
	_server_players[peer_id].emote_id = "" # a shot ends an emote
	var user_id := str(_peer_users[peer_id])
	var room_code := str(_user_rooms.get(user_id, ""))
	if room_code.is_empty() or not _rooms.has(room_code) or bool(_rooms[room_code].get("round_finished", false)) or not room_combat_allowed(_rooms[room_code]):
		return
	var shooter = _server_players[peer_id]
	if shooter.is_dead or now < shooter.reload_until_ms or str(shooter.event_id) == "FREEZE_FRAME" or str(shooter.equipped_weapon_id) != weapon_id:
		return
	var aim_direction := direction.normalized()
	if absf(aim_direction.y) > 0.94:
		return
	var facing := view_forward(shooter.look_yaw)
	if aim_direction.dot(facing) < 0.12:
		return
	# Spread is rolled here, from the server's own tracker and the shooter's server-side movement.
	var tracker = _shot_trackers.get(peer_id)
	if tracker == null:
		tracker = WEAPON_FEEL.Tracker.new()
		_shot_trackers[peer_id] = tracker
	var last_shot_ms := int(_last_blaster_ms.get(peer_id, 0))
	if last_shot_ms > 0:
		tracker.step(float(now - last_shot_ms) / 1000.0)
	var feel_profile: Dictionary = WEAPON_FEEL.profile(float(weapon.cooldown_ms) / 1000.0, float(weapon.range))
	var horizontal_speed := Vector2(shooter.velocity.x, shooter.velocity.z).length()
	var shot: Dictionary = WEAPON_FEEL.authoritative_shot(aim_direction, tracker, feel_profile, horizontal_speed, shooter.is_on_floor(), bool(shooter.sliding_active), aiming)
	var safe_direction: Vector3 = shot.direction
	_last_blaster_ms[peer_id] = now
	shooter.spawn_protect_left = 0.0
	shooter.shots_fired += 1
	_award_weapon_mastery(shooter, "blaster", 1)
	var eye_height := 0.90 if shooter.sliding_active else 1.45
	var origin: Vector3 = shooter.global_position + Vector3.UP * eye_height
	var endpoint := origin + safe_direction * float(weapon.range)
	var fire_room: Dictionary = _rooms[room_code]
	var room_peers: Array[int] = []
	var exclude: Array[RID] = []
	for member_user in fire_room.members.keys():
		var member_id := int(fire_room.members[member_user])
		if member_id > 0 and _server_players.has(member_id):
			room_peers.append(member_id)
			exclude.append(_server_players[member_id].get_rid())
	# One ray for most weapons; shotguns fire several pellets spread in a cone (the first goes straight).
	var pellet_count := clampi(int(weapon.get("pellets", 1)), 1, 16)
	var pellet_spread := float(weapon.get("pellet_spread_deg", 0.0))
	var pellet_ends := PackedVector3Array()
	var hits: Dictionary = {} # target peer -> {"damage", "head", "end"}
	var rewind := NET_SYNC.clamp_rewind(view_delay_ms)
	for pellet in range(pellet_count):
		var pellet_direction: Vector3 = safe_direction if pellet == 0 else WEAPON_FEEL.apply_spread(safe_direction, pellet_spread)
		var traced := _trace_pellet(shooter, origin, pellet_direction, float(weapon.range), exclude, room_peers, peer_id, rewind)
		pellet_ends.append(traced.endpoint)
		var traced_target := int(traced.target_peer)
		if traced_target != -1:
			var pellet_damage := NET_SYNC.hit_damage(float(weapon.damage), traced.endpoint, traced.base, float(traced.height))
			var entry: Dictionary = hits.get(traced_target, {"damage": 0.0, "head": false, "end": traced.endpoint})
			entry["damage"] = float(entry.damage) + pellet_damage
			entry["head"] = bool(entry.head) or NET_SYNC.is_headshot(traced.endpoint, traced.base, float(traced.height))
			hits[traced_target] = entry
	endpoint = pellet_ends[0]
	for target_peer in hits.keys():
		var target = _server_players[target_peer]
		var same_team: bool = str(shooter.team_id) != "" and str(shooter.team_id) == str(target.get("team_id"))
		if same_team or not target.has_method("apply_damage") or target.spawn_protect_left > 0.0:
			continue
		var weapon_damage := float(hits[target_peer].damage)
		var was_killed: bool = target.apply_damage(weapon_damage)
		shooter.shots_hit += 1
		if bool(hits[target_peer].head):
			shooter.headshots += 1
		_award_weapon_mastery(shooter, "blaster", 8)
		shooter.damage_dealt += weapon_damage
		target.damage_received += weapon_damage
		if was_killed:
			shooter.kills += 1
			_award_weapon_mastery(shooter, "blaster", 35)
			shooter.kill_streak += 1
			shooter.best_kill_streak = maxi(shooter.best_kill_streak, shooter.kill_streak)
			_award_kill_xp(room_code, shooter)
			_award_kill_money(room_code, shooter, str(weapon["class"]))
			target.deaths += 1
			target.kill_streak = 0
			target.killer_peer = peer_id
			target.killer_weapon = str(weapon.name)
			_award_killstreak(room_code, peer_id)
			_broadcast_kill_feed(room_code, peer_id, target_peer, str(weapon.name))
		shooter.score += 10 + (50 if was_killed else 0)
	var room: Dictionary = _rooms[room_code]
	for member_user in room.members.keys():
		var member_peer := int(room.members[member_user])
		if member_peer > 0:
			rpc_id(member_peer, "_client_blaster_fx", peer_id, origin, endpoint, weapon_id)
			if pellet_ends.size() > 1:
				rpc_id(member_peer, "_client_pellet_fx", peer_id, origin, pellet_ends, weapon_id)

## One ray of a shot: the world first, then every other player's capsule where they were on the shooter's
## screen (lag compensation). Returns {"endpoint", "target_peer" (-1 = none), "base", "height"}.
func _trace_pellet(shooter: Node3D, origin: Vector3, direction: Vector3, weapon_range: float, exclude: Array[RID], room_peers: Array[int], shooter_peer: int, rewind: int) -> Dictionary:
	var endpoint := origin + direction * weapon_range
	var query := PhysicsRayQueryParameters3D.create(origin, endpoint)
	query.exclude = exclude
	query.collide_with_areas = false
	var hit: Dictionary = shooter.get_world_3d().direct_space_state.intersect_ray(query)
	var best_distance := weapon_range
	if not hit.is_empty():
		endpoint = hit.position
		best_distance = origin.distance_to(endpoint)
	var result := {"endpoint": endpoint, "target_peer": -1, "base": Vector3.ZERO, "height": NET_SYNC.PLAYER_HEIGHT}
	for candidate in room_peers:
		if candidate == shooter_peer:
			continue
		var candidate_player = _server_players[candidate]
		if bool(candidate_player.get("is_dead")):
			continue
		var candidate_base: Vector3 = _lag_position(candidate, rewind, candidate_player.global_position)
		var candidate_height: float = _lag_height(candidate, rewind, NET_SYNC.PLAYER_HEIGHT_SLIDING if bool(candidate_player.get("sliding_active")) else NET_SYNC.PLAYER_HEIGHT)
		var candidate_distance := NET_SYNC.ray_capsule_distance(origin, direction, best_distance, candidate_base, NET_SYNC.PLAYER_RADIUS, candidate_height)
		if candidate_distance >= 0.0 and candidate_distance <= best_distance:
			best_distance = candidate_distance
			result["target_peer"] = candidate
			result["base"] = candidate_base
			result["height"] = candidate_height
	if int(result.target_peer) != -1:
		result["endpoint"] = origin + direction * best_distance
	return result

@rpc("any_peer", "call_remote", "reliable")
func _server_throw_grenade(direction: Vector3) -> void:
	if not multiplayer.is_server() or not is_finite(direction.x) or not is_finite(direction.y) or not is_finite(direction.z) or direction.length() < 0.9 or direction.length() > 1.1:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id) or not _server_players.has(peer_id):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_grenade_ms.get(peer_id, 0)) < 5000:
		return
	_server_players[peer_id].spawn_protect_left = 0.0
	_server_players[peer_id].emote_id = "" # a throw ends an emote
	var user_id := str(_peer_users[peer_id])
	var room_code := str(_user_rooms.get(user_id, ""))
	if room_code.is_empty() or not _rooms.has(room_code) or bool(_rooms[room_code].get("round_finished", false)) or not room_combat_allowed(_rooms[room_code]):
		return
	var thrower = _server_players[peer_id]
	if thrower.is_dead or str(thrower.event_id) == "FREEZE_FRAME":
		return
	var forward := Vector3(sin(thrower.look_yaw), 0.0, -cos(thrower.look_yaw))
	if direction.normalized().dot(forward) < 0.05:
		return
	_last_grenade_ms[peer_id] = now
	var grenade_id := _next_grenade_id
	_next_grenade_id += 1
	var origin: Vector3 = thrower.global_position + Vector3.UP * 1.35 + forward * 0.55
	var launch_velocity := direction.normalized() * 13.0 + Vector3.UP * 4.2
	var room: Dictionary = _rooms[room_code]
	var grenades: Array = room.get("grenades", [])
	grenades.append({"id": grenade_id, "owner": peer_id, "team": str(thrower.team_id), "position": origin, "velocity": launch_velocity, "fuse": 2.5})
	room.grenades = grenades
	_rooms[room_code] = room
	for member_uid in room.members.keys():
		var member_peer := int(room.members[member_uid])
		if member_peer > 0:
			rpc_id(member_peer, "_client_grenade_spawn", grenade_id, origin, launch_velocity)

func _server_step_grenades(room_code: String, room: Dictionary, delta: float) -> Dictionary:
	var grenades: Array = room.get("grenades", [])
	var keep: Array = []
	for grenade_value in grenades:
		var grenade: Dictionary = grenade_value
		var owner_peer := int(grenade.get("owner", 0))
		var exclude: Array = []
		if _server_players.has(owner_peer):
			exclude.append(_server_players[owner_peer].get_rid())
		var stepped: Dictionary = GRENADE_PHYSICS.step(grenade.get("position", Vector3.ZERO), grenade.get("velocity", Vector3.ZERO), delta, _room_space(room_code), exclude)
		grenade.position = stepped.position
		grenade.velocity = stepped.velocity
		grenade.fuse = float(grenade.get("fuse", 0.0)) - delta
		if float(grenade.fuse) <= 0.0:
			_server_detonate_grenade(room_code, grenade)
		else:
			keep.append(grenade)
	room.grenades = keep
	return room

func _server_detonate_grenade(room_code: String, grenade: Dictionary) -> void:
	var blast_position: Vector3 = grenade.get("position", Vector3.ZERO)
	var owner_peer := int(grenade.get("owner", 0))
	var owner_team := str(grenade.get("team", ""))
	var sphere := SphereShape3D.new()
	sphere.radius = 5.0
	var shape_query := PhysicsShapeQueryParameters3D.new()
	shape_query.shape = sphere
	shape_query.transform = Transform3D(Basis.IDENTITY, blast_position)
	shape_query.collide_with_areas = false
	var hits: Array[Dictionary] = _room_space(room_code).intersect_shape(shape_query, 64)
	var damaged: Dictionary = {}
	for hit in hits:
		var target: Object = hit.get("collider")
		if not target is CharacterBody3D or not target.has_method("apply_damage"):
			continue
		var target_peer := 0
		for candidate in _server_players.keys():
			if _server_players[candidate] == target:
				target_peer = int(candidate)
				break
		if target_peer <= 0 or damaged.has(target_peer) or bool(target.get("is_dead")):
			continue
		var target_team := str(target.get("team_id"))
		if owner_team != "" and target_team == owner_team:
			continue
		var distance := blast_position.distance_to(target.global_position)
		var damage := 85.0 * (1.0 - clampf(distance / 5.0, 0.0, 1.0))
		if damage >= 8.0:
			var killed: bool = target.apply_damage(damage)
			target.damage_received += damage
			if _server_players.has(owner_peer) and target_peer != owner_peer:
				_server_players[owner_peer].damage_dealt += damage
				_award_weapon_mastery(_server_players[owner_peer], "grenade", maxi(1, int(round(damage * 0.2))))
			damaged[target_peer] = true
			if killed:
				target.deaths += 1
				target.kill_streak = 0
				if target_peer != owner_peer:
					target.killer_peer = owner_peer
					target.killer_weapon = "GRENADE"
			if _server_players.has(owner_peer) and target_peer != owner_peer:
				if killed:
					_server_players[owner_peer].kills += 1
					_award_weapon_mastery(_server_players[owner_peer], "grenade", 45)
					_server_players[owner_peer].kill_streak += 1
					_server_players[owner_peer].best_kill_streak = maxi(_server_players[owner_peer].best_kill_streak, _server_players[owner_peer].kill_streak)
					_award_kill_xp(room_code, _server_players[owner_peer])
					_award_kill_money(room_code, _server_players[owner_peer], "grenade")
					_award_killstreak(room_code, owner_peer)
					_broadcast_kill_feed(room_code, owner_peer, target_peer, "GRENADE")
				_server_players[owner_peer].score += 8 + (45 if killed else 0)
	var room: Dictionary = _rooms.get(room_code, {})
	for member_uid in room.get("members", {}).keys():
		var member_peer := int(room.members[member_uid])
		if member_peer > 0:
			rpc_id(member_peer, "_client_grenade_explode", int(grenade.get("id", 0)), blast_position)



## Money for a kill in a competitive match (more for close-range weapons, little for the sniper).
func _award_kill_money(room_code: String, player, weapon_class: String) -> void:
	if not _rooms.has(room_code) or not _rooms[room_code].has("match"):
		return
	var reward: int = COMPETITIVE_MATCH.GRENADE_KILL_REWARD if weapon_class == "grenade" else COMPETITIVE_MATCH.kill_reward(weapon_class)
	player.money = COMPETITIVE_MATCH.add_money(int(player.money), reward)


## XP for a kill: a flat amount plus a small bonus that grows with the current kill streak.
func _award_kill_xp(room_code: String, player) -> void:
	var steps := clampi(int(player.kill_streak) - 1, 0, XP_STREAK_MAX_STEPS)
	_award_xp(room_code, player, XP_PER_KILL + steps * XP_STREAK_STEP)


## Adds XP to the running total (shown in the HUD) and to the match XP that is saved when the match ends.
## The DOUBLE_XP event doubles it for everybody in the room.
func _award_xp(room_code: String, player, amount: int) -> void:
	if player == null or amount <= 0:
		return
	var room: Dictionary = _rooms.get(room_code, {})
	if room_in_prematch(room):
		return
	if str(room.get("event_id", "")) == "DOUBLE_XP":
		amount *= 2
	player.match_xp = mini(XP_MATCH_CAP, int(player.match_xp) + amount)
	player.xp = int(player.xp) + amount


func _award_weapon_mastery(player, weapon_id: String, amount: int) -> void:
	if amount <= 0:
		return
	if weapon_id == "blaster":
		player.blaster_mastery_xp = mini(100000, int(player.blaster_mastery_xp) + amount)
	elif weapon_id == "grenade":
		player.grenade_mastery_xp = mini(100000, int(player.grenade_mastery_xp) + amount)

func _award_killstreak(room_code: String, killer_peer: int) -> void:
	if not _rooms.has(room_code) or not _server_players.has(killer_peer) or room_in_prematch(_rooms[room_code]):
		return
	var killer = _server_players[killer_peer]
	var streak := int(killer.kill_streak)
	var bonus_by_streak := {3: 20, 5: 40, 7: 60, 10: 100}
	if not bonus_by_streak.has(streak):
		return
	var bonus := int(bonus_by_streak[streak])
	killer.score += bonus
	var user_id := str(_peer_users.get(killer_peer, ""))
	var player_name := str(_profiles.get(user_id, {}).get("display_name", "Player"))
	var room: Dictionary = _rooms[room_code]
	for member_uid in room.members.keys():
		var member_peer := int(room.members[member_uid])
		if member_peer > 0:
			rpc_id(member_peer, "_client_killstreak", player_name, streak, bonus)

func _broadcast_kill_feed(room_code: String, killer_peer: int, victim_peer: int, weapon_name: String) -> void:
	if not _rooms.has(room_code):
		return
	var killer_uid := str(_peer_users.get(killer_peer, ""))
	var victim_uid := str(_peer_users.get(victim_peer, ""))
	var killer_name := str(_profiles.get(killer_uid, {}).get("display_name", "Player"))
	var victim_name := str(_profiles.get(victim_uid, {}).get("display_name", "Player"))
	var room: Dictionary = _rooms[room_code]
	for member_uid in room.members.keys():
		var member_peer := int(room.members[member_uid])
		if member_peer > 0:
			rpc_id(member_peer, "_client_kill_feed", killer_name, victim_name, weapon_name)


@rpc("authority", "call_remote", "reliable")
func _client_killstreak(player_name: String, streak: int, bonus: int) -> void:
	if not multiplayer.is_server():
		killstreak_received.emit(player_name, streak, bonus)

@rpc("authority", "call_remote", "reliable")
func _client_kill_feed(killer_name: String, victim_name: String, weapon_name: String) -> void:
	if not multiplayer.is_server():
		kill_feed_received.emit(killer_name, victim_name, weapon_name)

@rpc("authority", "call_remote", "unreliable")
func _client_grenade_spawn(grenade_id: int, origin: Vector3, launch_velocity: Vector3) -> void:
	if not multiplayer.is_server():
		grenade_spawn_received.emit(grenade_id, origin, launch_velocity)

@rpc("authority", "call_remote", "reliable")
func _client_grenade_explode(grenade_id: int, position_value: Vector3) -> void:
	if not multiplayer.is_server():
		grenade_exploded_received.emit(grenade_id, position_value)

## The pellets of a shotgun blast other than the first (which travels with _client_blaster_fx).
@rpc("authority", "call_remote", "unreliable")
func _client_pellet_fx(shooter_peer_id: int, origin: Vector3, endpoints: PackedVector3Array, weapon_id: String) -> void:
	if not multiplayer.is_server():
		pellet_fx_received.emit(shooter_peer_id, origin, endpoints, weapon_id)

@rpc("authority", "call_remote", "unreliable")
func _client_blaster_fx(shooter_peer_id: int, origin: Vector3, endpoint: Vector3, weapon_id: String) -> void:
	if not multiplayer.is_server():
		blaster_fx_received.emit(shooter_peer_id, origin, endpoint, weapon_id)

@rpc("any_peer", "call_remote", "reliable")
func _server_create_room(private_room: bool = true, mode: String = "ffa", map_index: int = 4) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id):
		return
	if not _allow_action(peer_id, "enter_room", ROOM_ACTION_MIN_MS):
		return
	if _server_refuse_while_draining(peer_id):
		return
	var user_id := str(_peer_users[peer_id])
	if not _room_slot_available(user_id):
		rpc_id(peer_id, "_client_room_error", "Server is full, try again in a moment")
		return
	_server_remove_from_room(user_id)
	var code := _generate_room_code()
	_rooms[code] = _new_room(code, user_id, not private_room, _sanitize_mode(mode), map_index)
	_assign_user_to_room(user_id, peer_id, code)
	_broadcast_room_state(code)

@rpc("any_peer", "call_remote", "reliable")
func _server_join_room(code: String) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id):
		return
	if not _allow_action(peer_id, "enter_room", ROOM_ACTION_MIN_MS):
		return
	if _server_refuse_while_draining(peer_id):
		return
	code = code.strip_edges().to_upper()
	if code.length() > MAX_ROOM_CODE_LENGTH or not _rooms.has(code):
		rpc_id(peer_id, "_client_room_error", "Room not found")
		return
	var room: Dictionary = _rooms[code]
	var user_id := str(_peer_users[peer_id])
	if bool(room.round_finished):
		rpc_id(peer_id, "_client_room_error", "This round has ended")
		return
	if room.members.size() >= int(room.max_players) and not room.members.has(user_id):
		rpc_id(peer_id, "_client_room_error", "Room is full")
		return
	if str(_user_rooms.get(user_id, "")) == code:
		_broadcast_room_state(code)
		return
	var guest_involved := open_mode and (_is_guest_user(user_id) or _is_guest_user(str(room.owner_uid)))
	if not bool(room.is_public) and str(room.owner_uid) != user_id and not guest_involved:
		var source_code := str(_user_rooms.get(user_id, ""))
		var friends := await _server_are_friends(user_id, str(room.owner_uid), str(_session_tokens.get(user_id, "")))
		if str(_peer_users.get(peer_id, "")) != user_id or str(_user_rooms.get(user_id, "")) != source_code:
			return
		if not friends:
			rpc_id(peer_id, "_client_room_error", "Private rooms are for friends only")
			return
		# The directory can change while the friendship request is in flight.
		if not _rooms.has(code) or _rooms[code] != room or bool(room.round_finished):
			rpc_id(peer_id, "_client_room_error", "This room is no longer available")
			return
		if room.members.size() >= int(room.max_players):
			rpc_id(peer_id, "_client_room_error", "Room is full")
			return
	_server_remove_from_room(user_id)
	_assign_user_to_room(user_id, peer_id, code)
	_broadcast_room_state(code)

@rpc("any_peer", "call_remote", "reliable")
func _server_quick_match(mode: String = "ffa", map_index: int = 4) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id):
		return
	if not _allow_action(peer_id, "enter_room", ROOM_ACTION_MIN_MS):
		return
	_server_quick_match_for_peer(peer_id, _sanitize_mode(mode), map_index)

func _server_quick_match_for_peer(peer_id: int, mode: String = "ffa", map_index: int = 4) -> void:
	var user_id := str(_peer_users.get(peer_id, ""))
	if user_id.is_empty():
		return
	if _server_refuse_while_draining(peer_id):
		return
	_server_remove_from_room(user_id)
	var target := ""
	for code in _rooms.keys():
		var room: Dictionary = _rooms[code]
		if bool(room.is_public) and str(room.get("mode", "ffa")) == _sanitize_mode(mode) and int(room.get("map_index", 0)) == ARENA_LAYOUT.sanitize_map(map_index) and not bool(room.round_finished) and room.members.size() < int(room.max_players):
			target = str(code)
			break
	if target.is_empty():
		if _rooms.size() >= max_rooms:
			rpc_id(peer_id, "_client_room_error", "Server is full, try again in a moment")
			rpc_id(peer_id, "_client_room_state", {})
			return
		target = _generate_room_code()
		_rooms[target] = _new_room(target, user_id, true, _sanitize_mode(mode), map_index)
	_assign_user_to_room(user_id, peer_id, target)
	_broadcast_room_state(target)

@rpc("any_peer", "call_remote", "reliable")
func _server_leave_room() -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var user_id := str(_peer_users.get(peer_id, ""))
	if user_id.is_empty():
		return
	_server_remove_from_room(user_id)
	rpc_id(peer_id, "_client_room_state", {})
	
@rpc("any_peer", "call_remote", "reliable")
func _server_invite_friend(friend_user_id: String) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var user_id := str(_peer_users.get(peer_id, ""))
	if user_id.is_empty():
		return
	if not _allow_action(peer_id, "invite", INVITE_MIN_MS):
		return
	var room_code := str(_user_rooms.get(user_id, ""))
	if room_code.is_empty() or not _user_peers.has(friend_user_id):
		rpc_id(peer_id, "_client_room_error", "Friend is offline or no room is active")
		return
	var friends := await _server_are_friends(user_id, friend_user_id, str(_session_tokens.get(user_id, "")))
	# Either player can leave while the friendship request is in flight.
	if not _peer_is_connected(peer_id) or str(_peer_users.get(peer_id, "")) != user_id:
		return
	if not friends:
		rpc_id(peer_id, "_client_room_error", "You can invite friends only")
		return
	if not _user_peers.has(friend_user_id) or not _profiles.has(user_id):
		rpc_id(peer_id, "_client_room_error", "Friend is offline or no room is active")
		return
	var friend_peer := int(_user_peers[friend_user_id])
	rpc_id(friend_peer, "_client_room_invite", str(_profiles[user_id].get("display_name", "Friend")), room_code)

func _server_are_friends(user_id: String, other_id: String, session_token: String) -> bool:
	var headers := PackedStringArray([
		"apikey: " + SUPABASE_KEY,
		"Content-Type: application/json",
		"x-oxenwar-server-secret: " + _server_secret
	])
	var result := await _http_json(HTTPClient.METHOD_POST,
		SUPABASE_URL + "/functions/v1/oxenwar-server-sync", headers,
		{"action": "check_friend", "session_token": session_token, "friend_user_id": other_id})
	if not result.get("ok", false):
		return false
	var data: Dictionary = result.get("data", {})
	return bool(data.get("is_friend", false))

## True when this player can open a new room: below the cap, or already alone in a room that closes
## when they leave it.
func _room_slot_available(user_id: String) -> bool:
	if _rooms.size() < max_rooms:
		return true
	var own_code := str(_user_rooms.get(user_id, ""))
	return _rooms.has(own_code) and _rooms[own_code].members.size() <= 1

static func _initial_round_left(mode: String) -> float:
	if mode == "competitive":
		return COMPETITIVE_MATCH.LIVE_SECONDS
	return 180.0 if mode == "demolition" else ROUND_SECONDS

func _new_room(code: String, owner_uid: String, public_room: bool, mode: String = "ffa", map_index: int = 4) -> Dictionary:
	map_index = ARENA_LAYOUT.sanitize_map(map_index)
	var room := _new_room_base(code, owner_uid, public_room, mode, map_index)
	BOMB_CARRY.fresh(room)
	if prematch_enabled:
		room["prematch"] = PRE_MATCH.new()
	if _sanitize_mode(mode) == "competitive":
		room["match"] = COMPETITIVE_MATCH.new()
		room["comp_planted"] = false
	return room

func _new_room_base(code: String, owner_uid: String, public_room: bool, mode: String, map_index: int) -> Dictionary:
	return {
		"code": code, "owner_uid": owner_uid, "is_public": public_room, "mode": _sanitize_mode(mode), "map_index": map_index, "grenades": [],
		"max_players": ROOM_CAPACITY, "members": {},
		"event_id": "", "event_left": 0.0,
		"event_clock": MEME_EVENTS.next_gap(_rng, false, true), "event_cooldowns": {}, "event_fail_streak": 0, "event_history": [], "previous_event": "", "round_left": _initial_round_left(_sanitize_mode(mode)),
		"round_id": str(Time.get_unix_time_from_system()) + "-" + code,
		"started_at_ms": Time.get_ticks_msec(),
		"round_finished": false,
		"time_of_day": TIME_OF_DAY.ids()[_rng.randi_range(0, TIME_OF_DAY.ids().size() - 1)], "round_no": 1,
		"phase": "playing", "vote_left": 0.0, "vote_options": [], "votes": {},
		"objective_winner_team": "", "bomb_planted": false, "bomb_site": "", "bomb_fuse": 0.0,
		"objective_interactor": 0, "objective_action": "", "objective_progress": 0.0,
		"hill_control": 0.0,
		"hill_points_red": 0.0,
		"hill_points_blue": 0.0,
		"persisted": {}
	}

## Every room lives in its own physics world (a SubViewport with its own World3D), so each room can
## use a different map and rooms cannot hit or collide with each other.
var _room_worlds: Dictionary = {}

func _ensure_room_world(code: String) -> SubViewport:
	if _room_worlds.has(code) and is_instance_valid(_room_worlds[code]):
		return _room_worlds[code]
	if not is_inside_tree() or not _rooms.has(code):
		return null
	var viewport := SubViewport.new()
	viewport.name = "RoomWorld_" + code
	viewport.own_world_3d = true
	viewport.size = Vector2i(2, 2)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.audio_listener_enable_3d = false
	add_child(viewport)
	PhysicsServer3D.space_set_active(viewport.find_world_3d().space, true)
	ARENA_LAYOUT.build_collision(viewport, int(_rooms[code].get("map_index", 0)))
	_room_worlds[code] = viewport
	return viewport

## Safest spawn for `player` in the room: out of enemy sight, far from enemies, not on top of anyone.
func _pick_spawn(room_code: String, player: Node, salt: int) -> Vector3:
	var room: Dictionary = _rooms.get(room_code, {})
	var enemies: Array = []
	var occupied: Array = []
	var members: Dictionary = room.get("members", {})
	for uid in members.keys():
		var other_peer := int(members[uid])
		if not _server_players.has(other_peer):
			continue
		var other = _server_players[other_peer]
		if other == player or other.is_dead:
			continue
		occupied.append(other.global_position)
		if str(player.team_id).is_empty() or str(other.team_id) != str(player.team_id):
			enemies.append(other.global_position)
	var space := _room_space(room_code)
	var can_see := func(from: Vector3, to: Vector3) -> bool:
		var query := PhysicsRayQueryParameters3D.create(Vector3(from.x, 1.7, from.z), Vector3(to.x, to.y + 1.4, to.z))
		query.collision_mask = 1
		var hit := space.intersect_ray(query)
		return hit.is_empty() or hit.get("collider") is CharacterBody3D
	var candidates := ARENA_LAYOUT.spawn_candidates(int(room.get("map_index", 0)), str(player.team_id))
	return SPAWN_SELECTOR.pick(candidates, enemies, occupied, can_see, salt)

func _room_space(code: String) -> PhysicsDirectSpaceState3D:
	var world := _ensure_room_world(code)
	if world != null:
		return world.find_world_3d().direct_space_state
	return get_viewport().world_3d.direct_space_state

func _move_player_to_room_world(peer_id: int, code: String) -> void:
	if not _server_players.has(peer_id):
		return
	var player = _server_players[peer_id]
	if _rooms.has(code):
		player.swim_map_index = int(_rooms[code].get("map_index", 0))
	var world := _ensure_room_world(code)
	if world != null and player.get_parent() != world:
		player.reparent(world, false)

func _return_player_to_lobby(peer_id: int) -> void:
	if _server_players.has(peer_id) and is_inside_tree() and _server_players[peer_id].get_parent() != self:
		_server_players[peer_id].reparent(self, false)

func _free_room_world(code: String) -> void:
	if _room_worlds.has(code):
		if is_instance_valid(_room_worlds[code]):
			_room_worlds[code].queue_free()
		_room_worlds.erase(code)

func _assign_user_to_room(user_id: String, peer_id: int, code: String) -> void:
	if not _rooms.has(code):
		return
	var room: Dictionary = _rooms[code]
	room.members[user_id] = peer_id
	if _sanitize_mode(str(room.get("mode", "ffa"))) in ["team_deathmatch", "king_of_the_hill", "demolition", "competitive"]:
		var red_count := 0
		var blue_count := 0
		for member_uid in room.members.keys():
			var member_peer := int(room.members[member_uid])
			if member_peer > 0 and _server_players.has(member_peer) and str(_server_players[member_peer].team_id) == "red":
				red_count += 1
			elif member_peer > 0 and _server_players.has(member_peer) and str(_server_players[member_peer].team_id) == "blue":
				blue_count += 1
		_server_players[peer_id].team_id = "red" if red_count <= blue_count else "blue"
	else:
		_server_players[peer_id].team_id = ""
	if room.has("prematch"):
		room.prematch.add_player(user_id)
	_rooms[code] = room
	_user_rooms[user_id] = code
	_last_room_code = code
	if _server_players.has(peer_id):
		_server_players[peer_id].set_physics_process(true)
		_move_player_to_room_world(peer_id, code)
		_pos_history.erase(peer_id)
		_shot_trackers.erase(peer_id)
		_last_blaster_ms.erase(peer_id)
		_reset_player_for_round(user_id, peer_id, str(code), room)
		# Joining a running match: nobody can be shot while their screen is still loading.
		if room.has("prematch") and room.prematch.is_live():
			_server_players[peer_id].spawn_protect_left = PRE_MATCH.LATE_JOIN_PROTECT_SECONDS

## A fresh start for one player: back at a spawn with full health and every match counter at zero. Used
## when somebody enters a room and when a room starts its next round.
## `keep_position` leaves the player where they already stand (the countdown put them there).
func _reset_player_for_round(user_id: String, peer_id: int, code: String, room: Dictionary, keep_position: bool = false) -> void:
	if not _server_players.has(peer_id):
		return
	var player_body = _server_players[peer_id]
	player_body.respawn_at(player_body.global_position if keep_position else _pick_spawn(code, player_body, peer_id))
	player_body.movement_locked = _prematch_locks_movement(room)
	_server_players[peer_id].emote_id = ""
	_server_players[peer_id].score = 0
	_server_players[peer_id].kills = 0
	_server_players[peer_id].kill_streak = 0
	_server_players[peer_id].best_kill_streak = 0
	_server_players[peer_id].blaster_mastery_xp = 0
	_server_players[peer_id].grenade_mastery_xp = 0
	_server_players[peer_id].match_xp = 0
	_server_players[peer_id].deaths = 0
	_server_players[peer_id].shots_fired = 0
	_server_players[peer_id].shots_hit = 0
	_server_players[peer_id].headshots = 0
	_server_players[peer_id].damage_dealt = 0.0
	_server_players[peer_id].damage_received = 0.0
	_server_players[peer_id].match_outcome = "abandoned"
	_player_joined_at_ms[user_id] = Time.get_ticks_msec()
	_server_players[peer_id].collection_counts.clear()
	_server_players[peer_id].secret_404_found = false
	_server_players[peer_id].apply_event(str(room.event_id))
	if room.has("match"):
		_comp_init_player(_server_players[peer_id], room)

func _server_remove_from_room(user_id: String) -> void:
	var old_code := str(_user_rooms.get(user_id, ""))
	if old_code.is_empty() or not _rooms.has(old_code):
		_user_rooms.erase(user_id)
		var current_peer := int(_user_peers.get(user_id, 0))
		if current_peer > 0 and _server_players.has(current_peer):
			_server_players[current_peer].set_physics_process(false)
		return
	var room: Dictionary = _rooms[old_code]
	var old_peer := int(room.members.get(user_id, 0))
	if room.has("prematch"):
		room.prematch.remove_player(user_id)
	if old_peer > 0 and _server_players.has(old_peer):
		_persist_room_member_result(old_code, user_id, _server_players[old_peer])
		_server_players[old_peer].input_vector = Vector2.ZERO
		_server_players[old_peer].velocity = Vector3.ZERO
		_server_players[old_peer].set_physics_process(false)
		_return_player_to_lobby(old_peer)
		for member_uid in room.members.keys():
			var member_peer := int(room.members[member_uid])
			if member_peer > 0 and member_peer != old_peer:
				rpc_id(member_peer, "_client_peer_left", old_peer)
	room.members.erase(user_id)
	_rooms[old_code] = room
	_user_rooms.erase(user_id)
	_player_joined_at_ms.erase(user_id)
	_broadcast_room_state(old_code)
	if room.members.is_empty():
		_rooms.erase(old_code)
		_free_room_world(old_code)

## Public address clients use to reach this server. OXENWAR_PUBLIC_HOST wins; Render and Fly.io are detected.
func _detect_public_host() -> String:
	var explicit := OS.get_environment("OXENWAR_PUBLIC_HOST").strip_edges()
	if not explicit.is_empty():
		return explicit.rstrip("/")
	var render_url := OS.get_environment("RENDER_EXTERNAL_URL").strip_edges()
	if render_url.begins_with("https://"):
		return "wss://" + render_url.trim_prefix("https://").rstrip("/")
	var fly_app := OS.get_environment("FLY_APP_NAME").strip_edges()
	if not fly_app.is_empty():
		return fly_app + ".fly.dev"
	return ""

func _server_process_directory(delta: float) -> void:
	if _directory_host.is_empty() or _directory_busy:
		return
	_directory_timer += delta
	var codes := PackedStringArray()
	for code in _rooms.keys():
		codes.append(str(code))
	codes.sort()
	var signature := "%d|%s" % [_server_players.size(), ",".join(codes)]
	var changed := signature != _directory_signature
	if directory_sync_due(_directory_attempted, _directory_failures, _directory_timer, changed):
		_sync_directory(signature)

## When to call the directory edge function: right away the first time, within ~2 seconds of a change, and
## otherwise a heartbeat every 25 seconds. After failures it backs off (10s, 20s, 40s ... max 300s) so a wrong
## secret or an outage can never turn into a request flood.
static func directory_sync_due(attempted: bool, failures: int, timer: float, changed: bool) -> bool:
	if not attempted:
		return true
	if failures > 0:
		return timer >= directory_retry_interval(failures)
	return (changed and timer >= 2.0) or timer >= 25.0

static func directory_retry_interval(failures: int) -> float:
	if failures <= 0:
		return 25.0
	return minf(10.0 * pow(2.0, float(failures - 1)), 300.0)

func _sync_directory(signature: String) -> void:
	_directory_busy = true
	_directory_attempted = true
	_directory_timer = 0.0
	var rooms: Array = []
	for code in _rooms.keys():
		if rooms.size() >= 200:
			break
		var room: Dictionary = _rooms[code]
		rooms.append({
			"code": str(code),
			"mode": _sanitize_mode(str(room.get("mode", "ffa"))),
			"map_index": ARENA_LAYOUT.sanitize_map(int(room.get("map_index", 0)))
		})
	var headers := PackedStringArray([
		"apikey: " + SUPABASE_KEY,
		"Content-Type: application/json",
		"x-oxenwar-server-secret: " + _server_secret
	])
	var result := await _http_json(HTTPClient.METHOD_POST, SUPABASE_URL + "/functions/v1/oxenwar-server-sync", headers, {
		"action": "sync_directory",
		"host": _directory_host,
		"player_count": _server_players.size(),
		"max_players": MAX_CLIENTS,
		"rooms": rooms
	})
	if result.get("ok", false):
		_directory_signature = signature
		_directory_failures = 0
		_directory_warned = false
	else:
		_directory_failures += 1
		if not _directory_warned:
			_directory_warned = true
			var status := int(result.get("status", 0))
			var hint := " (OXENWAR_SERVER_SECRET differs from the Supabase secret)" if status == 403 else ""
			push_warning("OxenWar server directory sync failed with HTTP status %d%s; retrying with backoff" % [status, hint])
	_directory_busy = false

func _generate_room_code() -> String:
	var alphabet := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var code := ""
	for i in range(6):
		code += alphabet.substr(_rng.randi_range(0, alphabet.length() - 1), 1)
	while _rooms.has(code):
		code = _generate_room_code()
	return code

func _server_process_rooms(delta: float) -> void:
	# A dropped input stream must not leave sprint or movement held indefinitely.
	var input_now := Time.get_ticks_msec()
	for peer in _server_players:
		if input_now - int(_last_input_ms.get(peer, input_now)) > 300:
			var body = _server_players[peer]
			body.input_vector = Vector2.ZERO
			body.sprinting = false
			body.jump_requested = false
			body.slide_requested = false
			body.dash_requested = false
	var now := Time.get_ticks_msec()
	for user_id in _sessions.keys():
		var session: Dictionary = _sessions[user_id]
		if now > int(session.expires):
			_persist_session_result(str(user_id), session)
			_sessions.erase(user_id)
			_player_joined_at_ms.erase(user_id)
			_user_rooms.erase(user_id)
			var code := str(session.get("room_code", ""))
			if _rooms.has(code):
				var room: Dictionary = _rooms[code]
				room.members.erase(user_id)
				_rooms[code] = room
				if room.members.is_empty():
					_rooms.erase(code)
					_free_room_world(code)
				else:
					_broadcast_room_state(code)
	_snapshot_accumulator += delta
	_record_position_history(now)
	for code in _rooms.keys():
		var room: Dictionary = _rooms[code]
		if bool(room.round_finished):
			if str(room.get("phase", "")) == "voting":
				room.vote_left = maxf(0.0, float(room.vote_left) - delta)
				if float(room.vote_left) <= 0.0:
					room = _start_next_round(str(code), room)
			_rooms[code] = room
			continue
		room = _server_step_grenades(str(code), room, delta)
		if room.has("prematch"):
			var warming_up := room_in_prematch(room)
			room = _server_step_prematch(str(code), room, delta)
			# Warm-up and countdown: fallen players come back, but no round clock, objective,
			# hill, events or round end. The match begins on the next tick after "match_start".
			if warming_up:
				_step_respawns(str(code), room, delta, true)
				_rooms[code] = room
				continue
		if is_competitive_room(room):
			room = _server_step_competitive(str(code), room, delta)
		else:
			room = _server_step_objective(str(code), room, delta)
			room.round_left = maxf(0.0, float(room.round_left) - delta)
			# Keep the round active until the fuse is resolved, even when the plant
			# timer runs out. The HUD displays the bomb fuse during this interval.
			if bool(room.get("bomb_planted", false)) and str(room.get("objective_winner_team", "")).is_empty():
				room.round_left = maxf(0.01, float(room.round_left))
			if str(room.get("mode", "")) == "demolition" and not bool(room.get("bomb_planted", false)) and float(room.round_left) <= 0.0 and str(room.get("objective_winner_team", "")).is_empty():
				room.objective_winner_team = "blue"
				room.objective_result = "DEFENDERS SURVIVED"
		_server_step_meme_event(str(code), room, delta)
		_step_respawns(str(code), room, delta, _respawns_allowed(room))
		if str(room.get("mode", "ffa")) == "king_of_the_hill":
			var red_inside := 0
			var blue_inside := 0
			var hill_center := Vector3(0, 1.5, 0)
			for hill_uid in room.members.keys():
				var hill_peer := int(room.members[hill_uid])
				if hill_peer <= 0 or not _server_players.has(hill_peer):
					continue
				var hill_player = _server_players[hill_peer]
				if hill_player.is_dead or hill_player.global_position.distance_to(hill_center) > 5.0:
					continue
				if str(hill_player.team_id) == "red":
					red_inside += 1
				elif str(hill_player.team_id) == "blue":
					blue_inside += 1
			if red_inside > 0 and blue_inside == 0:
				room.hill_control = minf(100.0, float(room.hill_control) + delta * 20.0)
			elif blue_inside > 0 and red_inside == 0:
				room.hill_control = maxf(-100.0, float(room.hill_control) - delta * 20.0)
			if float(room.hill_control) >= 100.0 and red_inside > 0 and blue_inside == 0:
				room.hill_points_red = float(room.hill_points_red) + delta
			elif float(room.hill_control) <= -100.0 and blue_inside > 0 and red_inside == 0:
				room.hill_points_blue = float(room.hill_points_blue) + delta
		if float(room.round_left) <= 0.0 and not bool(room.round_finished) and (not is_competitive_room(room) or str(room.match.phase) == COMPETITIVE_MATCH.PHASE_MATCH_END):
			room.round_finished = true
			room["snap_counter"] = 0
			var red_kills := 0
			var blue_kills := 0
			var ffa_winner_peer := 0
			var best_kills := -1
			var best_score := -1
			for member_uid in room.members.keys():
				var member_peer := int(room.members[member_uid])
				if member_peer <= 0 or not _server_players.has(member_peer):
					continue
				var candidate = _server_players[member_peer]
				if str(candidate.team_id) == "red":
					red_kills += int(candidate.kills)
				elif str(candidate.team_id) == "blue":
					blue_kills += int(candidate.kills)
				if int(candidate.kills) > best_kills or (int(candidate.kills) == best_kills and int(candidate.score) > best_score):
					best_kills = int(candidate.kills)
					best_score = int(candidate.score)
					ffa_winner_peer = member_peer
				elif int(candidate.kills) == best_kills and int(candidate.score) == best_score:
					ffa_winner_peer = 0
			if str(room.mode) == "king_of_the_hill":
				red_kills = int(round(float(room.hill_points_red)))
				blue_kills = int(round(float(room.hill_points_blue)))
			elif str(room.mode) == "demolition":
				red_kills = 1 if str(room.get("objective_winner_team", "")) == "red" else 0
				blue_kills = 1 if str(room.get("objective_winner_team", "")) == "blue" else 0
			elif is_competitive_room(room):
				red_kills = int(room.match.score_red)
				blue_kills = int(room.match.score_blue)
			for member_uid in room.members.keys():
				var member_peer := int(room.members[member_uid])
				var outcome := "draw"
				if str(room.mode) in ["team_deathmatch", "king_of_the_hill", "demolition", "competitive"]:
					if red_kills > blue_kills:
						outcome = "win" if _server_players.has(member_peer) and str(_server_players[member_peer].team_id) == "red" else "loss"
					elif blue_kills > red_kills:
						outcome = "win" if _server_players.has(member_peer) and str(_server_players[member_peer].team_id) == "blue" else "loss"
				elif ffa_winner_peer > 0:
					outcome = "win" if member_peer == ffa_winner_peer else "loss"
				if _server_players.has(member_peer):
					_server_players[member_peer].match_outcome = outcome
			for uid in room.members.keys():
				var finished_peer := int(room.members[uid])
				if finished_peer > 0 and _server_players.has(finished_peer):
					var finished_player = _server_players[finished_peer]
					finished_player.input_vector = Vector2.ZERO
					finished_player.velocity = Vector3.ZERO
					finished_player.set_physics_process(false)
					var round_xp := XP_ROUND_PARTICIPATION + (XP_ROUND_WIN if str(finished_player.match_outcome) == "win" else 0)
					_award_xp(str(code), finished_player, round_xp)
					_persist_room_member_result(str(code), str(uid), finished_player)
			room.phase = "voting"
			room.vote_left = vote_seconds
			room.votes = {}
			room.vote_options = MAP_VOTE.build_options(int(room.get("map_index", 0)), str(room.get("time_of_day", "day")), _rng)
			_rooms[code] = room
			_broadcast_room_state(str(code))
		_rooms[code] = room
	if _snapshot_accumulator >= SNAPSHOT_INTERVAL:
		_snapshot_accumulator = 0.0
		for code in _rooms.keys():
			_broadcast_snapshot(str(code))

func _step_respawns(code: String, room: Dictionary, delta: float, allowed: bool) -> void:
	if not allowed:
		return
	for uid in room.members.keys():
		var respawn_peer := int(room.members[uid])
		if respawn_peer <= 0 or not _server_players.has(respawn_peer):
			continue
		var respawn_player = _server_players[respawn_peer]
		if respawn_player.is_dead:
			respawn_player.respawn_left = maxf(0.0, respawn_player.respawn_left - delta)
			if respawn_player.respawn_left <= 0.0:
				respawn_player.respawn_at(_pick_spawn(code, respawn_player, respawn_peer))

## ---- Before the match (room["prematch"], scripts/pre_match.gd) -------------------------------------

## A round-based match has its own freeze time, so its countdown leaves players free to walk; every
## other mode stands the players on their spawns for the count.
func _prematch_locks_movement(room: Dictionary) -> bool:
	return room.has("prematch") and str(room["prematch"].stage) == PRE_MATCH.STAGE_COUNTDOWN and not room.has("match")

func _prematch_eligible(room: Dictionary) -> bool:
	if room.has("match"):
		return not _comp_players(room, "red").is_empty() and not _comp_players(room, "blue").is_empty()
	return not _comp_players(room).is_empty()

func _server_step_prematch(code: String, room: Dictionary, delta: float) -> Dictionary:
	var events: Array[String] = room.prematch.step(delta, _prematch_eligible(room))
	for event in events:
		match event:
			"load_timeout":
				for user_id in room.prematch.take_timed_out():
					_end_loading_protection(int(_user_peers.get(user_id, 0)))
			"countdown_started":
				_prematch_place_players(code, room)
			"countdown_cancelled":
				for member in _comp_players(room):
					member.movement_locked = false
			"match_start":
				room = _prematch_start_match(code, room)
	if not events.is_empty():
		_rooms[code] = room
		_broadcast_room_state(code)
	return room

## The countdown begins: warm-up leftovers go and (outside competitive) everybody stands on a spawn.
func _prematch_place_players(code: String, room: Dictionary) -> void:
	room.grenades = []
	for uid in room.members.keys():
		var peer := int(room.members[uid])
		if peer <= 0 or not _server_players.has(peer):
			continue
		var player = _server_players[peer]
		if not room.has("match"):
			player.respawn_at(_pick_spawn(code, player, peer))
			player.velocity = Vector3.ZERO
		player.movement_locked = _prematch_locks_movement(room)

## The match begins now: clocks, objective and every counter start from zero for everybody.
func _prematch_start_match(code: String, room: Dictionary) -> Dictionary:
	# After an interrupted competitive match everybody keeps their numbers (they are not saved yet).
	var carry := bool(room.get("carry_stats", false))
	room.erase("carry_stats")
	_reset_round_state(room)
	room.round_id = str(Time.get_unix_time_from_system()) + "-" + code + "-" + str(int(room.get("round_no", 1)))
	for uid in room.members.keys():
		var peer := int(room.members[uid])
		if peer > 0 and _server_players.has(peer):
			_server_players[peer].set_physics_process(true)
			if not carry:
				_reset_player_for_round(str(uid), peer, code, room, true)
			_pos_history.erase(peer)
		if _sessions.has(uid) and not carry:
			_reset_session_counters(_sessions[uid])
	if room.has("match"):
		_comp_reset_economy(room, COMPETITIVE_MATCH.START_MONEY)
		room = _comp_handle_events(code, room, room.match.begin_match())
	print("OXENWAR_MATCH_START room=", code, " mode=", str(room.mode), " players=", _comp_players(room).size())
	return room

## Somebody whose connection dropped in warm-up comes back to a clean sheet.
func _reset_session_counters(session: Dictionary) -> void:
	for key in ["score", "match_xp", "kills", "deaths", "kill_streak", "best_kill_streak", "shots_fired", "shots_hit",
			"blaster_mastery_xp", "grenade_mastery_xp", "playtime_seconds"]:
		session[key] = 0
	session["damage_dealt"] = 0.0
	session["damage_received"] = 0.0
	session["health"] = 100.0
	session["dead"] = false
	session["respawn_left"] = 0.0
	session["collections"] = {}
	session["already_persisted"] = false

## Everything a new round of this room starts from (not the players).
func _reset_round_state(room: Dictionary) -> void:
	room.round_left = _initial_round_left(str(room.get("mode", "ffa")))
	room.started_at_ms = Time.get_ticks_msec()
	room.round_finished = false
	room.objective_winner_team = ""
	room.objective_result = "PLANT THE ENERGY CORE"
	room.bomb_planted = false
	room.bomb_site = ""
	room.bomb_fuse = 0.0
	room.objective_interactor = 0
	room.objective_action = ""
	room.objective_progress = 0.0
	BOMB_CARRY.assign(room, _server_players)
	room.hill_control = 0.0
	room.hill_points_red = 0.0
	room.hill_points_blue = 0.0
	room.grenades = []
	if room.has("match"):
		room.match.reset()
		room["comp_planted"] = false
	room.persisted = {}
	room.persisting = {}
	room.erase("reports")
	room["snap_counter"] = 0
	MEME_EVENTS.cancel(room, _rng)
	room.event_clock = MEME_EVENTS.next_gap(_rng, false, true)

## ---- Round-based competitive match (room["match"], scripts/competitive_match.gd) -------------------

## Dead players come back only in warm-up; in a competitive match everybody returns at the next round.
func _respawns_allowed(room: Dictionary) -> bool:
	var mode := str(room.get("mode", ""))
	if mode == "demolition":
		return false
	if room.has("match"):
		return str(room.match.phase) == COMPETITIVE_MATCH.PHASE_WARMUP
	return true

## How many players the team has, counting a disconnected player whose seat is still held for the reconnect.
func _comp_team_count(room: Dictionary, team: String) -> int:
	var count := 0
	for uid in room.members.keys():
		var peer := int(room.members[uid])
		if peer > 0 and _server_players.has(peer):
			if str(_server_players[peer].team_id) == team:
				count += 1
		elif peer <= 0 and _sessions.has(uid) and str(_sessions[uid].get("team_id", "")) == team:
			count += 1
	return count

## Every connected player of the room (optionally of one team) as server player nodes.
func _comp_players(room: Dictionary, team: String = "") -> Array:
	var result: Array = []
	for uid in room.members.keys():
		var peer := int(room.members[uid])
		if peer > 0 and _server_players.has(peer):
			var member = _server_players[peer]
			if team.is_empty() or str(member.team_id) == team:
				result.append(member)
	return result

func _comp_apply_phase_flags(room: Dictionary) -> void:
	var locked: bool = bool(room.match.movement_locked())
	for member in _comp_players(room):
		member.movement_locked = locked

## A fresh bank and only the free pistol: the start of a match and of the second half.
func _comp_reset_economy(room: Dictionary, money: int) -> void:
	for member in _comp_players(room):
		member.money = money
		member.owned_weapons = {WEAPON_CATALOG.FREE_ID: true}
		member.equipped_weapon_id = WEAPON_CATALOG.FREE_ID
		member.reload_until_ms = 0

## Sets up a player that enters (or re-enters) a competitive room: warm-up gives a full bank to try
## everything; a match in progress gives the starting money and makes the newcomer wait for the next round.
func _comp_init_player(player, room: Dictionary) -> void:
	var round_state = room.match
	player.owned_weapons = {WEAPON_CATALOG.FREE_ID: true}
	player.equipped_weapon_id = WEAPON_CATALOG.FREE_ID
	player.money = COMPETITIVE_MATCH.MONEY_CAP if str(round_state.phase) == COMPETITIVE_MATCH.PHASE_WARMUP else COMPETITIVE_MATCH.START_MONEY
	player.movement_locked = bool(round_state.movement_locked())
	var waits_for_next_round: bool = str(round_state.phase) in [COMPETITIVE_MATCH.PHASE_LIVE, COMPETITIVE_MATCH.PHASE_ROUND_END, COMPETITIVE_MATCH.PHASE_HALFTIME, COMPETITIVE_MATCH.PHASE_MATCH_END]
	if waits_for_next_round:
		player.is_dead = true
		player.health = 0.0
		player.respawn_left = 0.0
		player.killer_peer = 0

func _server_step_competitive(code: String, room: Dictionary, delta: float) -> Dictionary:
	var round_state = room.match
	var phase := str(round_state.phase)
	if phase == COMPETITIVE_MATCH.PHASE_MATCH_END:
		room.round_left = 0.0 # hands over to the common match-end handling below
		return room
	var red_count := _comp_team_count(room, "red")
	var blue_count := _comp_team_count(room, "blue")
	if phase == COMPETITIVE_MATCH.PHASE_WARMUP:
		room.round_left = COMPETITIVE_MATCH.LIVE_SECONDS
		if red_count > 0 and blue_count > 0:
			_comp_reset_economy(room, COMPETITIVE_MATCH.START_MONEY)
			room = _comp_handle_events(code, room, round_state.begin_match())
		return room
	if red_count == 0 or blue_count == 0:
		return _comp_abort_to_warmup(code, room)
	var events: Array[String] = []
	if phase == COMPETITIVE_MATCH.PHASE_LIVE:
		room = _server_step_objective(code, room, delta)
		if bool(room.get("bomb_planted", false)):
			room["comp_planted"] = true
		var winner := str(room.get("objective_winner_team", ""))
		if winner.is_empty():
			events = round_state.tick(delta)
			if "round_timeout" in events:
				events.erase("round_timeout")
				# The defenders hold when the clock runs out, unless the core is armed: then the fuse decides.
				if not bool(room.get("bomb_planted", false)):
					winner = "blue"
					room.objective_winner_team = "blue"
					room.objective_result = "TIME EXPIRED • DEFENDERS HOLD"
		if not winner.is_empty():
			room = _comp_end_round(code, room, winner)
			return room
	else:
		events = round_state.tick(delta)
	room.round_left = maxf(0.01, float(round_state.phase_left))
	return _comp_handle_events(code, room, events)

## Acts on what the match clock reported (see CompetitiveMatch.tick).
func _comp_handle_events(code: String, room: Dictionary, events: Array) -> Dictionary:
	var round_state = room.match
	for event in events:
		match str(event):
			"next_round":
				room = _comp_prepare_round(code, room)
			"halftime":
				_comp_swap_sides(room)
			"match_end":
				room.round_left = 0.0
	# Only the end of the whole match may take the common round clock to zero.
	room.round_left = maxf(0.01, float(round_state.phase_left)) if str(round_state.phase) != COMPETITIVE_MATCH.PHASE_MATCH_END else 0.0
	_comp_apply_phase_flags(room)
	if not events.is_empty():
		_broadcast_room_state(code)
	return room

## Everybody back on their team's spawn, full health; survivors keep their weapons, the fallen get the pistol.
func _comp_prepare_round(code: String, room: Dictionary) -> Dictionary:
	room.objective_winner_team = ""
	room.objective_result = "PLANT THE ENERGY CORE"
	room.bomb_planted = false
	room.bomb_site = ""
	room.bomb_fuse = 0.0
	room.objective_interactor = 0
	room.objective_action = ""
	room.objective_progress = 0.0
	room["comp_planted"] = false
	BOMB_CARRY.fresh(room) # the core is handed out by the first live tick, after everybody is back on a spawn
	room.grenades = []
	room.round_id = str(Time.get_unix_time_from_system()) + "-" + code + "-r" + str(int(room.match.round_no))
	var slots := {"red": 0, "blue": 0}
	var map_index := int(room.get("map_index", 0))
	for member in _comp_players(room):
		var team := str(member.team_id)
		if member.is_dead:
			member.owned_weapons = {WEAPON_CATALOG.FREE_ID: true}
		if not member.owned_weapons.has(member.equipped_weapon_id):
			member.equipped_weapon_id = WEAPON_CATALOG.FREE_ID
		var slot := int(slots.get(team, 0))
		slots[team] = slot + 1
		member.set_physics_process(true)
		member.respawn_at(_comp_spawn_for(map_index, team, slot))
		member.spawn_protect_left = 0.0
		member.emote_id = ""
	return room

## Where the `slot`-th player of `team` starts a round (a hook so tests can bring both teams together).
func _comp_spawn_for(map_index: int, team: String, slot: int) -> Vector3:
	return ARENA_LAYOUT.spawn_position(map_index, team, slot % 8)

## Half-time: colours (and with them attack / defence) swap, banks and weapons reset.
func _comp_swap_sides(room: Dictionary) -> void:
	for member in _comp_players(room):
		member.team_id = "blue" if str(member.team_id) == "red" else ("red" if str(member.team_id) == "blue" else "")
	_comp_reset_economy(room, COMPETITIVE_MATCH.START_MONEY)

func _comp_end_round(code: String, room: Dictionary, winner: String) -> Dictionary:
	var round_state = room.match
	var rewards: Dictionary = round_state.end_round(winner, str(room.get("objective_result", "")), bool(room.get("comp_planted", false)))
	if (rewards.events as Array).is_empty():
		return room
	for member in _comp_players(room):
		var team := str(member.team_id)
		if team == "red" or team == "blue":
			member.money = COMPETITIVE_MATCH.add_money(int(member.money), int(rewards[team]))
	room.grenades = []
	room.round_left = maxf(0.01, float(round_state.phase_left))
	_comp_apply_phase_flags(room)
	_broadcast_room_state(code)
	return room

## A team emptied out (everybody left): the match cannot go on, so go back to warm-up with a full bank.
func _comp_abort_to_warmup(code: String, room: Dictionary) -> Dictionary:
	room.match.reset()
	if room.has("prematch"):
		room.prematch.reset()
		room["carry_stats"] = true
		# No event keeps running through a warm-up.
		MEME_EVENTS.cancel(room, _rng)
		for member in _comp_players(room):
			member.apply_event("")
	room.objective_winner_team = ""
	room.objective_result = "PLANT THE ENERGY CORE"
	room.bomb_planted = false
	room.bomb_site = ""
	room.bomb_fuse = 0.0
	room.objective_interactor = 0
	room.objective_action = ""
	room.objective_progress = 0.0
	room["comp_planted"] = false
	room.grenades = []
	room.round_left = COMPETITIVE_MATCH.LIVE_SECONDS
	_comp_reset_economy(room, COMPETITIVE_MATCH.MONEY_CAP)
	for member in _comp_players(room):
		member.movement_locked = false
		if member.is_dead:
			member.respawn_at(_pick_spawn(code, member, int(member.get_instance_id() % 997)))
	_broadcast_room_state(code)
	return room


func _server_step_meme_event(code: String, room: Dictionary, delta: float) -> void:
	var alive: Array[int] = []
	for member in room.members.values():
		var peer := int(member)
		if _server_players.has(peer) and not _server_players[peer].is_dead and not _is_loading(room, peer):
			alive.append(peer)
	var changed := MEME_EVENTS.step(room, delta, _rng, alive)
	if room.round_left <= 0.0 and not str(room.event_id).is_empty():
		MEME_EVENTS.cancel(room, _rng)
		changed = true
	if changed:
		for member in room.members.values():
			if _server_players.has(int(member)):
				_server_players[int(member)].apply_event(str(room.event_id))
	if str(room.event_id) == MEME_EVENTS.OX_STAMPEDE:
		_server_step_stampede(code, room, alive, delta)
		return
	if str(room.event_id) != MEME_EVENTS.SUNSHINE or bool(room.event_impact):
		return
	var peer := int(room.event_target)
	if not alive.has(peer):
		MEME_EVENTS.cancel(room, _rng)
		return
	var target = _server_players[peer]
	var aim: Vector3 = target.global_position + Vector3.UP * 1.0
	if not bool(room.event_actor_ready):
		room.event_actor = Vector3(0, 14, 0)
		room.event_actor_ready = true
		return
	var chase_delta := MEME_EVENTS.count_down(room, delta)
	if chase_delta <= 0.0:
		return
	var start: Vector3 = room.event_actor
	var next := MEME_EVENTS.track(start, aim, chase_delta)
	var space := _room_space(code)
	if space == null:
		return
	if start.is_equal_approx(next) and start.distance_to(aim) > 0.18:
		return
	var query := PhysicsRayQueryParameters3D.create(start, next, 1, [target.get_rid()])
	if not space.intersect_ray(query).is_empty():
		# Fly across cover at roof height before attempting a new approach.
		var overhead := Vector3(aim.x, 14.0, aim.z) if start.y >= 13.9 else Vector3(start.x, 14.0, start.z)
		next = MEME_EVENTS.track(start, overhead, chase_delta)
		query.to = next
		if not space.intersect_ray(query).is_empty():
			return
	room.event_actor = next
	if next.distance_to(aim) <= 0.18 and _kill_ignoring_protection(target):
		target.deaths += 1
		target.kill_streak = 0
		room.event_impact = true
		room.event_left = minf(float(room.event_left), 3.0)


## OX STAMPEDE: the herd's route and timing come from ox_stampede.gd (a function of the event clock, the same one the
## clients draw). Every step the server asks it whether the herd passed over each living player since the last step.
## Arena events kill outright and give nobody credit.
func _server_step_stampede(code: String, room: Dictionary, alive: Array[int], delta: float) -> void:
	var variant := int(room.get("event_variant", 0))
	var elapsed := float(MEME_EVENTS.config(MEME_EVENTS.OX_STAMPEDE).duration) - float(room.event_left)
	for peer in alive:
		var victim = _server_players[peer]
		if MEME_EVENTS.OX.hits(variant, elapsed - delta, elapsed, victim.global_position) and _kill_ignoring_protection(victim):
			victim.deaths += 1
			victim.kill_streak = 0
			victim.killer_peer = 0
			victim.killer_weapon = "ox_stampede"
			_broadcast_arena_kill(code, peer, "THE HERD", "OX STAMPEDE")


## A kill-feed line for a death that nobody caused: the killer column shows `source`.
func _broadcast_arena_kill(room_code: String, victim_peer: int, source: String, cause: String) -> void:
	if not _rooms.has(room_code):
		return
	var victim_uid := str(_peer_users.get(victim_peer, ""))
	var victim_name := str(_profiles.get(victim_uid, {}).get("display_name", "Player"))
	var room: Dictionary = _rooms[room_code]
	for member_uid in room.members.keys():
		var member_peer := int(room.members[member_uid])
		if member_peer > 0 and multiplayer.get_peers().has(member_peer):
			rpc_id(member_peer, "_client_kill_feed", source, victim_name, cause)


func _collection_list(player) -> Array[String]:
	return _collection_list_from_counts(player.collection_counts)

func _collection_list_from_counts(counts: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for collection_id in counts.keys():
		var quantity := mini(512 - result.size(), int(counts[collection_id]))
		for i in range(maxi(0, quantity)):
			result.append(str(collection_id))
	return result

func _persist_session_result(user_id: String, session: Dictionary) -> void:
	if bool(session.get("already_persisted", false)):
		return
	var counts: Dictionary = session.get("collections", {})
	await _persist_result_values(
		user_id, str(session.get("session_token", "")),
		int(session.get("score", 0)), int(session.get("match_xp", 0)),
		_collection_list_from_counts(counts), int(session.get("kills", 0)),
		int(session.get("deaths", 0)), float(session.get("damage_dealt", 0.0)),
		int(session.get("shots_fired", 0)), int(session.get("shots_hit", 0)),
		int(session.get("playtime_seconds", 0)), str(session.get("outcome", "abandoned")),
		int(session.get("blaster_mastery_xp", 0)), int(session.get("grenade_mastery_xp", 0))
	)

func _persist_room_member_result(room_code: String, user_id: String, player) -> void:
	if not _rooms.has(room_code):
		return
	var room: Dictionary = _rooms[room_code]
	if room_unscored(room):
		return # warm-up is not a played match
	var persisted: Dictionary = room.get("persisted", {})
	var persisting: Dictionary = room.get("persisting", {})
	if persisted.has(user_id) or persisting.has(user_id):
		return
	persisting[user_id] = true
	room["persisting"] = persisting
	var saved := await _persist_user_result(user_id, player)
	persisting.erase(user_id)
	if saved:
		persisted[user_id] = true
		room["persisted"] = persisted
	elif _sessions.has(user_id) and str(_sessions[user_id].get("room_code", "")) == room_code:
		# A disconnect while saving deferred its retry to reservation expiry.
		_sessions[user_id]["already_persisted"] = false

func _persist_user_result(user_id: String, player) -> bool:
	var joined_at := int(_player_joined_at_ms.get(user_id, Time.get_ticks_msec()))
	var playtime := maxi(0, int((Time.get_ticks_msec() - joined_at) / 1000))
	return await _persist_result_values(
		user_id, str(_session_tokens.get(user_id, "")), int(player.score),
		int(player.match_xp), _collection_list(player), int(player.kills),
		int(player.deaths), float(player.damage_dealt), int(player.shots_fired),
		int(player.shots_hit), playtime, str(player.match_outcome),
		int(player.blaster_mastery_xp), int(player.grenade_mastery_xp)
	)

func _persist_result_values(user_id: String, session_token: String, score: int, xp: int, collections: Array, kills: int, deaths: int, damage_dealt: float, shots_fired: int, shots_hit: int, playtime_seconds: int, outcome: String, mastery_blaster_xp: int, mastery_grenade_xp: int) -> bool:
	if user_id.is_empty() or _is_guest_user(user_id):
		return true
	if session_token.is_empty() or _server_secret.is_empty():
		push_warning("OXENWAR_SERVER_SECRET or server session is missing; match results cannot be persisted.")
		return false
	var payload := {
		"action": "sync_result",
		"session_token": session_token,
		"score": clampi(score, 0, 20000),
		"xp": clampi(xp, 0, 50000),
		"collections": collections,
		"kills": clampi(kills, 0, 5000),
		"deaths": clampi(deaths, 0, 5000),
		"damage_dealt": clampf(damage_dealt, 0.0, 10000000.0),
		"shots_fired": clampi(shots_fired, 0, 20000),
		"shots_hit": clampi(shots_hit, 0, 20000),
		"playtime_seconds": clampi(playtime_seconds, 0, 7200),
		"outcome": outcome if ["win", "loss", "draw", "abandoned"].has(outcome) else "abandoned",
		"blaster_mastery_xp": clampi(mastery_blaster_xp, 0, 100000),
		"grenade_mastery_xp": clampi(mastery_grenade_xp, 0, 100000)
	}
	var headers := PackedStringArray([
		"apikey: " + SUPABASE_KEY,
		"Content-Type: application/json",
		"x-oxenwar-server-secret: " + _server_secret
	])
	var result := await _http_json(HTTPClient.METHOD_POST, SUPABASE_URL + "/functions/v1/oxenwar-server-sync", headers, payload)
	if not result.get("ok", false):
		push_warning("OxenWar result sync failed with HTTP status %d" % int(result.get("status", 0)))
		return false
	return true

func _meme_snapshot(room: Dictionary) -> Dictionary:
	if room.get("event_id") == MEME_EVENTS.OX_STAMPEDE:
		return {"kind": "stampede", "serial": int(room.get("event_serial", 0)), "variant": int(room.get("event_variant", 0)),
			"elapsed": float(MEME_EVENTS.config(MEME_EVENTS.OX_STAMPEDE).duration) - float(room.event_left)}
	if room.get("event_id") != MEME_EVENTS.SUNSHINE:
		return {}
	return {"serial": int(room.event_serial), "target": int(room.event_target),
		"actor": room.event_actor, "warning": float(room.event_warning), "impact": bool(room.event_impact)}


func _broadcast_snapshot(code: String) -> void:
	if not _rooms.has(code):
		return
	var room: Dictionary = _rooms[code]
	var states := {}
	var counter := int(room.get("snap_counter", 0))
	room["snap_counter"] = counter + 1
	var member_signature := ""
	var now_ms := Time.get_ticks_msec()
	var peer_states := {}
	for user_id in room.members.keys():
		var peer_id := int(room.members[user_id])
		if peer_id <= 0 or not _server_players.has(peer_id):
			continue
		member_signature += "%d," % peer_id
		peer_states[peer_id] = str(user_id)
	# Slow fields (names, colours, xp, mastery...) go out every FULL_STATE_EVERY-th snapshot and
	# whenever someone joins or leaves; every other snapshot carries only what changes quickly.
	var full_state: bool = counter % FULL_STATE_EVERY == 0 or str(room.get("snap_members", "")) != member_signature
	room["snap_members"] = member_signature
	for peer_id in peer_states.keys():
		var user_id := str(peer_states[peer_id])
		var player = _server_players[peer_id]
		var profile: Dictionary = _profiles.get(user_id, {})
		var state := {
			"position": player.global_position, "yaw": player.rotation.y, "grounded": player.is_on_floor(), "match_outcome": player.match_outcome,
			"team_id": str(player.team_id), "emote_id": str(player.emote_id), "is_swimming": bool(player.is_swimming),
			"score": player.score, "kills": player.kills, "deaths": player.deaths, "kill_streak": player.kill_streak,
			"reload_left": maxf(0.0, float(player.reload_until_ms - now_ms) / 1000.0),
			"equipped_weapon_id": player.equipped_weapon_id, "skin_id": str(player.skins.get(player.equipped_weapon_id, "")), "shots_hit": player.shots_hit, "headshots": player.headshots, "damage_received": player.damage_received,
			"stamina": player.stamina, "exhausted": player.stamina_model.exhausted, "sliding": player.sliding_active, "pitch": player.look_pitch,
			"health": player.health, "dead": player.is_dead, "respawn_left": player.respawn_left, "spawn_protect_left": player.spawn_protect_left,
			"money": int(player.money), "owned_mask": WEAPON_CATALOG.owned_mask(player.owned_weapons),
			"ping": int(_peer_ping.get(peer_id, 0)),
			"input_seq": int(_last_input_seq.get(peer_id, 0)), "input_age_ms": maxi(0, now_ms - int(_last_input_ms.get(peer_id, now_ms)))
		}
		# Who to show on the kill cam (0 = nobody: a fall, an arena event or a self kill). Always sent, so a
		# client that merges partial snapshots never keeps the killer of an earlier death.
		state["killer_peer"] = int(player.killer_peer) if player.is_dead else 0
		state["killer_weapon"] = str(player.killer_weapon) if player.is_dead else ""
		if full_state:
			state["display_name"] = str(profile.get("display_name", "Player"))
			state["color"] = _color_for_profile(profile)
			state["outfit_id"] = str(profile.get("outfit_id", "outfit_default"))
			state["accessory_id"] = profile.get("accessory_id")
			state["best_kill_streak"] = player.best_kill_streak
			state["blaster_mastery_xp"] = player.blaster_mastery_xp
			state["grenade_mastery_xp"] = player.grenade_mastery_xp
			state["shots_fired"] = player.shots_fired
			state["damage_dealt"] = player.damage_dealt
			state["xp"] = player.xp
			state["match_xp"] = player.match_xp
			state["collections"] = player.collection_counts.duplicate(true)
			state["secret_404_found"] = player.secret_404_found
		states[peer_id] = state
	for user_id in room.members.keys():
		var peer_id := int(room.members[user_id])
		if peer_id > 0:
			rpc_id(peer_id, "_client_receive_snapshot", states, str(room.event_id),
				float(room.event_left), float(room.round_left), str(room.code), str(room.mode), float(room.hill_control), float(room.hill_points_red), float(room.hill_points_blue), bool(room.get("bomb_planted", false)), str(room.get("bomb_site", "")), float(room.get("bomb_fuse", 0.0)), float(room.get("objective_progress", 0.0)), str(room.get("objective_action", "")), str(room.get("objective_result", "PLANT THE ENERGY CORE")), _meme_snapshot(room), BOMB_CARRY.public_state(room))

func _broadcast_room_state(code: String) -> void:
	if not _rooms.has(code):
		return
	var room: Dictionary = _rooms[code]
	var roster: Array[Dictionary] = []
	for user_id in room.members.keys():
		var peer_id := int(room.members[user_id])
		roster.append({
			"user_id": user_id,
			"display_name": str(_profiles.get(user_id, {}).get("display_name", "Player")),
			"online": peer_id > 0,
			"team_id": str(_server_players[peer_id].team_id) if peer_id > 0 and _server_players.has(peer_id) else "",
			"ready": room.has("prematch") and bool(room.prematch.is_ready(str(user_id))),
			"loading": room.has("prematch") and bool(room.prematch.is_loading(str(user_id))),
		})
	var state := {"code": code, "is_public": bool(room.is_public), "mode": str(room.get("mode", "ffa")), "map_index": int(room.get("map_index", 0)), "members": roster, "max_players": int(room.max_players)}
	state.merge(_vote_state(room))
	if room.has("match"):
		state["match"] = room.match.to_dict()
	if room.has("prematch"):
		state["prematch"] = room.prematch.to_dict()
	for user_id in room.members.keys():
		var peer_id := int(room.members[user_id])
		if peer_id > 0:
			rpc_id(peer_id, "_client_room_state", state)

## What every client needs to know about the round and the vote between rounds.
func _vote_state(room: Dictionary) -> Dictionary:
	var members_peers: Dictionary = {}
	for uid in room.members.keys():
		members_peers[int(room.members[uid])] = true
	var live_votes: Dictionary = {}
	for voter in (room.get("votes", {}) as Dictionary).keys():
		if members_peers.has(int(voter)):
			live_votes[voter] = room.votes[voter]
	var options: Array = room.get("vote_options", [])
	return {
		"time_of_day": TIME_OF_DAY.sanitize(str(room.get("time_of_day", "day"))), "round_no": int(room.get("round_no", 1)),
		"phase": str(room.get("phase", "playing")), "vote_left": float(room.get("vote_left", 0.0)),
		"vote_options": options, "vote_counts": MAP_VOTE.counts(options.size(), live_votes),
	}

## The room's vote is over: apply the winning option, reset the round and put everybody back in.
func _start_next_round(code: String, room: Dictionary) -> Dictionary:
	var options: Array = room.get("vote_options", [])
	var live_votes: Dictionary = {}
	var online_members := 0
	for uid in room.members.keys():
		var peer := int(room.members[uid])
		if peer > 0:
			online_members += 1
			if (room.get("votes", {}) as Dictionary).has(peer):
				live_votes[peer] = room.votes[peer]
	var chosen := MAP_VOTE.winner(options.size(), live_votes, _rng)
	if chosen >= 0:
		var option: Dictionary = options[chosen]
		room.time_of_day = TIME_OF_DAY.sanitize(str(option.get("time_of_day", room.get("time_of_day", "day"))))
		# More maps join here: a winning option with another map_index rebuilds the room world.
	room.round_no = int(room.get("round_no", 1)) + 1
	room.erase("carry_stats")
	room.phase = "playing"
	room.vote_left = 0.0
	room.vote_options = []
	room.votes = {}
	_reset_round_state(room)
	room.round_id = str(Time.get_unix_time_from_system()) + "-" + code + "-" + str(room.round_no)
	if room.has("prematch"):
		room.prematch.begin_next_round()
	for uid in room.members.keys():
		var peer := int(room.members[uid])
		if peer > 0 and _server_players.has(peer):
			_server_players[peer].set_physics_process(true)
			_reset_player_for_round(str(uid), peer, code, room)
		if _sessions.has(uid):
			_sessions[uid]["already_persisted"] = false
	_rooms[code] = room
	_broadcast_room_state(code)
	print("OXENWAR_ROUND_START room=", code, " round=", int(room.round_no), " time=", str(room.time_of_day), " voters=", live_votes.size(), "/", online_members)
	return room

## Vote for one of the options of the vote between two rounds.
func request_cast_vote(option_index: int) -> void:
	if is_authenticated and not is_dedicated_server and option_index >= 0:
		rpc_id(1, "_server_cast_vote", option_index)

@rpc("any_peer", "call_remote", "reliable")
func _server_cast_vote(option_index: int) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _peer_users.has(peer_id) or not _allow_action(peer_id, "vote", 150):
		return
	var room_code := str(_user_rooms.get(str(_peer_users[peer_id]), ""))
	if room_code.is_empty() or not _rooms.has(room_code):
		return
	var room: Dictionary = _rooms[room_code]
	if str(room.get("phase", "")) != "voting" or not MAP_VOTE.is_valid_vote((room.get("vote_options", []) as Array).size(), option_index):
		return
	var votes: Dictionary = room.get("votes", {})
	votes[peer_id] = option_index
	room.votes = votes
	_rooms[room_code] = room
	_broadcast_room_state(room_code)

func _color_for_profile(profile: Dictionary) -> String:
	var colors := {"color_cyan": "#27D7E7", "color_violet": "#9B70FF", "color_orange": "#FF9B42", "color_lime": "#A7E34B"}
	return str(colors.get(str(profile.get("avatar_color_id", "color_cyan")), "#27D7E7"))

var session_restored_on_auth := false

@rpc("authority", "call_remote", "reliable")
func _client_auth_result(ok: bool, message: String, user_id: String = "", display_name: String = "", color_id: String = "", session_restored: bool = false) -> void:
	if multiplayer.is_server():
		return
	if not ok and is_authenticated:
		# A late "no" (a repeated sign-in the server refused) must not sign out a session that works.
		return
	is_authenticated = ok
	session_restored_on_auth = ok and session_restored
	if ok:
		local_user_id = user_id
		local_player_name = display_name
		connection_status_changed.emit("Authenticated • " + display_name)
		authentication_changed.emit(true, message)
	else:
		connection_status_changed.emit(message)
		authentication_changed.emit(false, message)

@rpc("authority", "call_remote", "reliable")
func _client_room_state(state: Dictionary) -> void:
	if multiplayer.is_server():
		return
	var announced_room := str(state.get("code", ""))
	if announced_room != _client_cache_room:
		_clear_client_room()
		_client_cache_room = announced_room
	room_state_changed.emit(state)

@rpc("authority", "call_remote", "reliable")
func _client_room_error(message: String) -> void:
	if not multiplayer.is_server():
		connection_status_changed.emit("Room: " + message)

@rpc("authority", "call_remote", "reliable")
func _client_room_invite(owner_name: String, room_code: String) -> void:
	if not multiplayer.is_server():
		invite_received.emit(owner_name, room_code)

@rpc("authority", "call_remote", "unreliable_ordered")
func _client_receive_snapshot(states: Dictionary, event_id: String, event_left: float, round_left: float, room_code: String, mode: String, hill_control: float, hill_points_red: float, hill_points_blue: float, bomb_planted: bool, bomb_site: String, bomb_fuse: float, objective_progress: float, objective_action: String, objective_result: String, meme: Dictionary = {}, bomb_carry: Dictionary = {}) -> void:
	if multiplayer.is_server():
		return
	# The reliable roster selects the active room. An in-flight snapshot from
	# a room we left must not recreate its avatars or update its clock.
	if room_code.is_empty() or room_code != _client_cache_room:
		return
	for key in states.keys():
		var peer_id := int(key)
		# Snapshots may be partial: keep the slow fields from the last full one.
		var state: Dictionary = _client_state_cache.get(peer_id, {}).duplicate()
		state.merge(states[key], true)
		_client_state_cache[peer_id] = state
		if peer_id == multiplayer.get_unique_id():
			local_state_received.emit(state)
		else:
			player_state_received.emit(peer_id, state)
	for cached_peer in _client_state_cache.keys():
		if not states.has(cached_peer):
			_client_state_cache.erase(cached_peer)
	for key in states.keys():
		var incoming_peer := int(key)
		if incoming_peer != multiplayer.get_unique_id():
			_client_peer_ids[incoming_peer] = true
	for peer_id in _client_peer_ids.keys():
		if not states.has(peer_id):
			_forget_client_peer(int(peer_id))
	room_state_changed.emit({
		"code": room_code, "meme": meme, "event_id": event_id, "event_left": event_left,
		"round_left": round_left, "mode": mode,
		"hill_control": hill_control, "hill_points_red": hill_points_red, "hill_points_blue": hill_points_blue,
		"bomb_planted": bomb_planted, "bomb_site": bomb_site, "bomb_fuse": bomb_fuse,
		"objective_progress": objective_progress, "objective_action": objective_action, "objective_result": objective_result,
		"bomb_carry": _sanitize_carry(bomb_carry)
	})

## The carry dictionary as the server sent it, reduced to the three fields with the right types.
static func _sanitize_carry(raw: Dictionary) -> Dictionary:
	var position = raw.get("position", Vector3.ZERO)
	return {"carrier": int(raw.get("carrier", 0)) if raw.get("carrier", 0) is int else 0, "dropped": bool(raw.get("dropped", false)) if raw.get("dropped", false) is bool else false,
		"position": position if position is Vector3 and (position as Vector3).is_finite() else Vector3.ZERO}

@rpc("authority", "call_remote", "reliable")
func _client_peer_left(peer_id: int) -> void:
	if not multiplayer.is_server():
		_forget_client_peer(peer_id)

func _exit_tree() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()


## Arena events (not players) kill outright, so spawn protection does not stop them.
func _kill_ignoring_protection(target: Node) -> bool:
	target.spawn_protect_left = 0.0
	return target.apply_damage(target.health)
