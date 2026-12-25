extends CharacterBody3D
## Server-owned movement body. Clients submit input only; this node owns physics.

const EMOTE_CATALOG := preload("res://scripts/emote_catalog.gd")
const WALK_SPEED := 6.0
const SPRINT_SPEED := 9.0
const SLIDE_SPEED := 11.0
const JUMP_VELOCITY := 7.0
const DASH_SPEED := 15.0
const DASH_TIME := 0.16
const DASH_COOLDOWN := 1.0
const GRAVITY := 18.0
const MAX_STAMINA := 100.0
const MAX_HEALTH := 100.0
const RESPAWN_SECONDS := 4.0
## Short invulnerability after (re)spawning; it ends early when the player shoots or throws.
const SPAWN_PROTECTION_SECONDS := 2.0

var spawn_protect_left := 0.0
const JUMP_BUFFER_TIME := 0.14
const COYOTE_TIME := 0.12
const SLIDE_DURATION := 0.7
const SLIDE_STAMINA_COST := 12.0

var input_vector := Vector2.ZERO
var look_yaw := 0.0
var look_pitch := 0.0 ## radians, positive looks up; shown on other players' weapons
var jump_requested := false
var sprinting := false
var sliding := false
var slide_requested := false
var dash_requested := false
## Stamina rules are shared with the local player (scripts/stamina_model.gd). `stamina` stays a plain number for
## everything that reads or spends it; spending pauses the refill and emptying the bar sets the exhausted lock.
var stamina_model := StaminaModel.new()
var stamina: float:
	get:
		return stamina_model.value
	set(next):
		stamina_model.value = next
## True while this body sprints (asked for it, forward input, not exhausted); the snapshot sends it.
var sprint_active := false
var health := MAX_HEALTH
var team_id := ""
var is_dead := false
## Who killed this player last (peer id, 0 = nobody) and with what; shown by the kill cam.
var killer_peer := 0
var killer_weapon := ""
var respawn_left := 0.0
var score := 0
var kills := 0
var deaths := 0
var kill_streak := 0
var best_kill_streak := 0
var blaster_mastery_xp := 0
var grenade_mastery_xp := 0
var equipped_weapon_id := "assault_rifle"
## Round-based competitive mode only: the bank, the weapons bought this life (id -> true) and the freeze
## time lock. Other modes leave all three alone (everything is allowed there).
var money := 0
var owned_weapons: Dictionary = {}
var movement_locked := false
## Chosen weapon skins (weapon id -> skin id), checked against this player's XP by the server.
var skins: Dictionary = {}
var reload_until_ms := 0
var shots_fired := 0
var shots_hit := 0
var headshots := 0
var damage_dealt := 0.0
var damage_received := 0.0
var match_outcome := "abandoned"
var emote_id := ""
var is_swimming := false
## The dedicated server builds map 4 (see main.gd), so its swim zone is that map's.
var swim_map_index := 0
var xp := 0
var match_xp := 0
var collection_counts: Dictionary = {}
var secret_404_found := false
var event_id := ""
var speed_scale := 1.0
var gravity_scale := 1.0
var _dash_left := 0.0
var _dash_cooldown := 0.0
var _dash_direction := Vector3.ZERO
var _slide_left := 0.0
var _jump_buffer_left := 0.0
var _coyote_left := 0.0
var _collider: CollisionShape3D
var _capsule: CapsuleShape3D
var _was_sliding := false
var sliding_active := false

func _ready() -> void:
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if is_instance_valid(_collider):
		_capsule = _collider.shape as CapsuleShape3D
	floor_snap_length = CharacterMovement.FLOOR_SNAP_LENGTH

func _physics_process(delta: float) -> void:
	rotation.y = look_yaw
	spawn_protect_left = maxf(0.0, spawn_protect_left - delta)
	if movement_locked and not is_dead:
		# Freeze time: the player may look around and buy, but cannot walk, jump, slide or dash.
		input_vector = Vector2.ZERO
		jump_requested = false
		dash_requested = false
		slide_requested = false
		sprinting = false
		sprint_active = false
	if is_dead:
		input_vector = Vector2.ZERO
		velocity = Vector3.ZERO
		jump_requested = false
		dash_requested = false
		slide_requested = false
		sprinting = false
		sprint_active = false
		return
	# An emote is a pose for standing still (same rule as the local player, emote_catalog.gd).
	if emote_id != "" and EMOTE_CATALOG.is_interrupted(input_vector, is_on_floor(), _was_sliding, jump_requested or dash_requested or slide_requested):
		emote_id = ""
	if event_id == "FREEZE_FRAME":
		velocity = Vector3.ZERO
		move_and_slide()
		return
	_dash_left = maxf(0.0, _dash_left - delta)
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_jump_buffer_left = maxf(0.0, _jump_buffer_left - delta)
	if is_on_floor():
		_coyote_left = COYOTE_TIME
	else:
		_coyote_left = maxf(0.0, _coyote_left - delta)
		velocity.y = CharacterMovement.apply_gravity(velocity.y, GRAVITY, gravity_scale, delta)

	if jump_requested:
		_jump_buffer_left = JUMP_BUFFER_TIME
	jump_requested = false

	if slide_requested and is_on_floor() and stamina >= SLIDE_STAMINA_COST and not _was_sliding:
		_set_sliding(true)
		_slide_left = SLIDE_DURATION
		stamina -= SLIDE_STAMINA_COST
	slide_requested = false
	if _was_sliding:
		_slide_left = maxf(0.0, _slide_left - delta)
		if _slide_left <= 0.0 or _jump_buffer_left > 0.0:
			_set_sliding(false)

	if _jump_buffer_left > 0.0 and _coyote_left > 0.0 and stamina >= 8.0:
		_set_sliding(false)
		velocity.y = JUMP_VELOCITY
		stamina -= 8.0
		_jump_buffer_left = 0.0
		_coyote_left = 0.0

	var local_direction := Vector3(input_vector.x, 0.0, input_vector.y)
	var direction := local_direction.rotated(Vector3.UP, look_yaw).normalized()
	if dash_requested and _dash_cooldown <= 0.0 and stamina >= 20.0:
		_set_sliding(false)
		_dash_direction = direction if direction.length() > 0.1 else -global_basis.z
		_dash_direction.y = 0.0
		_dash_direction = _dash_direction.normalized()
		_dash_left = DASH_TIME
		_dash_cooldown = DASH_COOLDOWN
		stamina -= 20.0
	dash_requested = false

	if _dash_left > 0.0:
		sprint_active = false
		velocity.x = _dash_direction.x * DASH_SPEED * speed_scale
		velocity.z = _dash_direction.z * DASH_SPEED * speed_scale
	else:
		# Sprinting needs a forward input and a rested player. With REVERSE_PANIC the server flips the input
		# vector, so the player's own intent is the un-flipped one (the client does the same).
		var intent := -input_vector if event_id == "REVERSE_PANIC" else input_vector
		sprint_active = not _was_sliding and stamina_model.can_sprint(sprinting, intent)
		var target_speed := SLIDE_SPEED if _was_sliding else (SPRINT_SPEED if sprint_active else WALK_SPEED)
		target_speed *= speed_scale
		var next_horizontal := CharacterMovement.step_horizontal(Vector2(velocity.x, velocity.z), Vector2(direction.x, direction.z), target_speed, is_on_floor(), _was_sliding, event_id == "ICE_WORLD", delta)
		velocity.x = next_horizontal.x
		velocity.z = next_horizontal.y
		stamina_model.tick(delta, sprint_active, _was_sliding)
	move_and_slide()
	is_swimming = MapWorldBuilder.in_swim_zone(swim_map_index, global_position) and not is_dead

func apply_damage(amount: float) -> bool:
	if is_dead or amount <= 0.0 or spawn_protect_left > 0.0:
		return false
	health = maxf(0.0, health - amount)
	emote_id = "" # a hit ends an emote
	if health <= 0.0:
		is_dead = true
		reload_until_ms = 0
		respawn_left = RESPAWN_SECONDS
		input_vector = Vector2.ZERO
		velocity = Vector3.ZERO
		sprinting = false
		dash_requested = false
		slide_requested = false
		_set_sliding(false)
		return true
	return false

func respawn_at(spawn_position: Vector3) -> void:
	global_position = spawn_position
	velocity = Vector3.ZERO
	health = MAX_HEALTH
	is_dead = false
	killer_peer = 0
	killer_weapon = ""
	reload_until_ms = 0
	respawn_left = 0.0
	spawn_protect_left = SPAWN_PROTECTION_SECONDS
	stamina_model.reset()
	sprint_active = false
	input_vector = Vector2.ZERO
	jump_requested = false
	dash_requested = false
	slide_requested = false
	sprinting = false
	_dash_left = 0.0
	_dash_cooldown = 0.0
	_dash_direction = Vector3.ZERO
	_slide_left = 0.0
	_jump_buffer_left = 0.0
	_coyote_left = 0.0
	is_swimming = MapWorldBuilder.in_swim_zone(swim_map_index, spawn_position)
	_set_sliding(false)

func _set_sliding(enabled: bool) -> void:
	if _was_sliding == enabled or not is_instance_valid(_collider) or not is_instance_valid(_capsule):
		return
	_was_sliding = enabled
	sliding_active = enabled
	_capsule.height = 1.0 if enabled else 1.8
	_collider.position.y = 0.5 if enabled else 0.9

func apply_event(next_event: String) -> void:
	event_id = next_event
	gravity_scale = 0.55 if next_event == "LOW_GRAVITY" else 1.0
	match next_event:
		"BONK_MODE": speed_scale = 1.3
		"NPC_MODE": speed_scale = 0.78
		"ICE_WORLD": speed_scale = 0.82
		"FREEZE_FRAME":
			speed_scale = 0.0
			velocity.x = 0.0
			velocity.z = 0.0
		_: speed_scale = 1.0
