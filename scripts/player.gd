extends CharacterBody3D
class_name ArcadePlayer

const CharacterVisuals = preload("res://scripts/character_visuals.gd")
const EMOTE_CATALOG := preload("res://scripts/emote_catalog.gd")
const CharacterMotionRig = preload("res://scripts/character_motion_rig.gd")
const WEAPON_MODEL = preload("res://scripts/weapon_model.gd")
const SKELETAL_AVATAR = preload("res://scripts/skeletal_avatar.gd")
const WEAPON_FEEL = preload("res://scripts/weapon_feel.gd")
const FOOTSTEPS = preload("res://scripts/footstep_audio.gd")
const LOOK_CONTROL = preload("res://scripts/look_control.gd")
const USER_SETTINGS_SCRIPT = preload("res://scripts/user_settings.gd")
const AUDIO_BUSES = preload("res://scripts/audio_buses.gd")
const WEAPON_VIEW_ANIM = preload("res://scripts/weapon_viewmodel_anim.gd")
const WEAPON_HOLD = preload("res://scripts/weapon_hold.gd")
const VIEWMODEL_FX = preload("res://scripts/viewmodel_fx.gd")
const VIEWMODEL_ARMS = preload("res://scripts/viewmodel_arms.gd")
const WEAPON_AUDIO = preload("res://scripts/weapon_audio.gd")
const SFX_BANK_PLAYER = preload("res://scripts/sfx_bank.gd")

## Name, cooldown, range, colour ... of every weapon: the catalog is the single source of truth.
const WEAPON_CATALOG = preload("res://scripts/weapon_catalog.gd")
const WEAPON_STATS := WEAPON_CATALOG.WEAPONS

signal collected(points: int)
signal reload_requested(weapon_id: String)
## An offline shot (no server): origin, aimed direction (spread applied) and weapon, for the practice bots to judge.
signal offline_shot(origin: Vector3, direction: Vector3, weapon_id: String)

const WALK_SPEED := 6.0
const SPRINT_SPEED := 9.0
const SLIDE_SPEED := 11.0
const JUMP_VELOCITY := 7.0
const DASH_SPEED := 15.0
const DASH_TIME := 0.16
const DASH_COOLDOWN := 1.0
const MAX_STAMINA := 100.0
const GRAVITY := 18.0
const JUMP_BUFFER_TIME := 0.14
const COYOTE_TIME := 0.12
const SLIDE_DURATION := 0.7
const SLIDE_STAMINA_COST := 12.0

var look_sensitivity := 0.0022
var _recoil_scale := 1.0
var pitch := 0.0
## Stamina rules are shared with the server body (scripts/stamina_model.gd). `stamina` stays a plain number
## for the HUD and everything that spends it; the exhausted lock lives in the model.
var stamina_model := StaminaModel.new()
var stamina: float:
	get:
		return stamina_model.value
	set(next):
		stamina_model.value = next
## True while the player really sprints: asked for it, pushes forward, not exhausted. The weapon pose and
## the HUD read this instead of the raw key.
var sprint_active := false
var health := 100.0
var is_dead := false
var respawn_left := 0.0
var dash_cooldown := 0.0
var dash_left := 0.0
var slide_left := 0.0
var event_gravity_scale := 1.0
var event_speed_scale := 1.0
var score := 0
var gyro_enabled := true
var touch_sensitivity := 1.0
## Set each frame by main.gd from the touch aim assist (1 = no slowdown).
var look_assist_scale := 1.0
var touch_acceleration := 0.0
var ads_sensitivity := 0.72
var gyro_sensitivity := 1.0
var gyro_invert_yaw := false
var gyro_invert_pitch := false
var gyro_bias := Vector3.ZERO
var _look_finger := -1 ## index of the finger that owns touch look, -1 when none
var device_look_scale := 1.0 ## finger travel on this screen compared with the reference phone
var _dash_direction := Vector3.ZERO
var _camera: Camera3D
var _aim_held := false
var _reverse_movement := false
var _body_mesh: MeshInstance3D
var _collider: CollisionShape3D
var _capsule: CapsuleShape3D
var _jump_buffer_left := 0.0
var _coyote_left := 0.0
var _is_sliding := false
var _footstep_player: AudioStreamPlayer3D
var _footstep_distance := 0.0
var player_name := "Player"
var cosmetic_color := Color("#27D7E7")
var cosmetic_outfit := "outfit_default"
var cosmetic_accessory := "accessory_cap"
var is_admin := false
var admin_fly_enabled := false
var admin_god_mode := false
var admin_hammer_equipped := false
var _admin_hammer: Node3D
var _blaster_audio: AudioStreamPlayer3D
var _blaster_model: Node3D
var _blaster_cooldown := 0.0
## First-person weapon presentation (sway, bob, ADS, recoil springs, reload, raise). The model sits
## under _weapon_pivot, which receives this layer's pose; the model keeps its own tweens.
var _view_anim = WEAPON_VIEW_ANIM.new()
## Owns the camera FOV and eye height (scripts/camera_feel.gd); nothing else writes them while in first person.
var _camera_feel := CameraFeel.new()
var _weapon_pivot: Node3D
## 0..1 how far the weapon is pulled back from a close wall (visual only).
var _wall_blend := 0.0
var _view_arms: Node3D
var _prev_look := Vector2.ZERO
## The weapon the character carries in the world (seen in third person and the intro).
var _tp_weapon: Node3D
## Skinned third-person body (skeletal_avatar.gd). The procedural body keeps animating but is not rendered.
var _avatar: Node3D
var _tp_weapon_info: Dictionary = {}
var _tp_kick := 0.0
var _look_primed := false
var _feel = WEAPON_FEEL.Tracker.new()
## The local character is hidden from the first-person camera, so players never saw their own model.
## A short orbit intro when the match starts, and a C / VIEW toggle for a third-person camera, show it.
const INTRO_SECONDS := 2.6
const THIRD_PERSON_OFFSET := Vector3(0.55, 0.2, 3.1)
var third_person := false
var _intro_left := INTRO_SECONDS
var _view_was_external := false
var _prev_on_floor := true
var _prev_fall_speed := 0.0
const WEAPON_REST := Vector3(0.27, -0.24, -0.48)
## The first-person model is drawn a little smaller than life so a long stock does not fill the screen.
const VIEW_SCALE := 0.8
var _weapon_equip_tween: Tween
var _weapon_inspect_tween: Tween
var _weapon_fire_tween: Tween
var selected_weapon_id := WEAPON_CATALOG.DEFAULT_ID
var arsenal_open := false
## Set by the HUD while a full-screen overlay (results, pause) is open: no firing or looking.
var ui_blocked := false
## Competitive match: no walking during freeze time, no shooting outside live rounds (the server enforces both).
var movement_locked := false
var combat_locked := false
var active_emote := ""
var _emote_clock := 0.0
var _emote_music: AudioStreamPlayer
var _emote_base_rotation := Vector3.ZERO
var _swimwear_root: Node3D
var _character_detail_root: Node3D
var _motion_rig: Node3D
var _motion_clock := 0.0
var is_swimming := false
## Which map's swim zone applies (see MapWorldBuilder.in_swim_zone); set by main.
var swim_map_index := 0

func _ready() -> void:
	preload("res://scripts/input_bindings.gd").ensure()
	load_input_settings()
	floor_snap_length = CharacterMovement.FLOOR_SNAP_LENGTH
	_build_visuals()
	_setup_footstep_audio()
	_setup_blaster()
	if not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_visuals() -> void:
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.38
	_capsule.height = 1.8
	_collider = CollisionShape3D.new()
	_collider.shape = _capsule
	_collider.position.y = 0.9
	add_child(_collider)

	_body_mesh = MeshInstance3D.new()
	var body := CapsuleMesh.new()
	body.radius = 0.38
	body.height = 1.8
	_body_mesh.mesh = body
	# Golden Pilot, Ghost-Ops and Neon Cyan Riot trolls use their own costume colors.
	var suit_color := CharacterVisuals.suit_color_for(cosmetic_outfit, cosmetic_color)
	if cosmetic_outfit == "outfit_iron_vanguard":
		suit_color = Color("#A92332")
	elif cosmetic_outfit == "outfit_web_sentinel":
		suit_color = Color("#B52D3D")
	_body_mesh.material_override = _material(suit_color)
	CharacterVisuals.apply_body_shape(_body_mesh, cosmetic_outfit)
	_add_selected_accessory()
	_body_mesh.position.y = 0.9
	add_child(_body_mesh)
	_build_swimwear()
	_character_detail_root = CharacterVisuals.build(_body_mesh, cosmetic_outfit, cosmetic_color)
	_motion_rig = CharacterMotionRig.build(_body_mesh, suit_color, cosmetic_outfit)
	if cosmetic_outfit == "outfit_iron_vanguard" or cosmetic_outfit == "outfit_web_sentinel":
		_add_hero_skin_details()

	# Keep the local avatar out of the first-person camera while preserving shadows.
	_set_visual_layer_recursive(self, 2)
	_build_avatar()
	_camera = Camera3D.new()
	_camera.position = Vector3(0, 1.55, -0.34)
	_camera.current = true
	_camera.fov = 86.0
	_camera.near = 0.05
	_camera.far = 300.0
	_camera.cull_mask = 1
	add_child(_camera)

	var halo_scene: PackedScene = load("res://assets/CosmicHalo_Cosmetic.glb")
	if halo_scene:
		var halo := halo_scene.instantiate()
		halo.scale = Vector3.ONE * 0.003
		halo.position = Vector3(0, 2.0, 0)
		_set_visual_layer_recursive(halo, 2)
		add_child(halo)


## The skinned character other players also see. Like the rest of the body it is only drawn by the external
## camera (render layer 2); the procedural body stays in the tree, animated, but is given no render layer.
func _build_avatar() -> void:
	var avatar := SKELETAL_AVATAR.new()
	avatar.name = "SkeletalAvatar"
	if not avatar.build(cosmetic_outfit, cosmetic_color):
		avatar.free()
		return
	add_child(avatar)
	_avatar = avatar
	_set_visual_layer_recursive(avatar, 2)
	_set_visual_layer_recursive(_body_mesh, 0)


func _set_visual_layer_recursive(node: Node, layer_mask: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layer_mask
	for child in node.get_children():
		_set_visual_layer_recursive(child, layer_mask)

func _add_hero_skin_details() -> void:
	# Original rounded hero-inspired silhouettes, shared with remote players and the preview.
	CharacterVisuals.add_hero_details(_body_mesh, cosmetic_outfit)

func _add_selected_accessory() -> void:
	# Fitted to the head and attached to the body so it follows the head's motion.
	CharacterVisuals.add_accessory(_body_mesh, cosmetic_accessory, cosmetic_color)


func _build_swimwear() -> void:
	_swimwear_root = Node3D.new()
	_swimwear_root.name = "BeachSwimwear"
	_swimwear_root.visible = false
	_body_mesh.add_child(_swimwear_root)

	var shirt := MeshInstance3D.new()
	shirt.name = "BeachShirt"
	var shirt_mesh := CapsuleMesh.new()
	shirt_mesh.radius = 0.31
	shirt_mesh.height = 0.54
	shirt.mesh = shirt_mesh
	shirt.position = Vector3(0.0, 0.02, 0.0)
	shirt.material_override = _material(Color("#16A6C8"))
	_swimwear_root.add_child(shirt)

	var shorts := MeshInstance3D.new()
	shorts.name = "SwimShorts"
	var shorts_mesh := SphereMesh.new()
	shorts_mesh.radius = 0.30
	shorts_mesh.height = 0.60
	shorts.mesh = shorts_mesh
	shorts.scale = Vector3(1.12, 0.62, 0.82)
	shorts.position = Vector3(0.0, -0.17, 0.0)
	shorts.material_override = _material(Color("#FFB347"))
	_swimwear_root.add_child(shorts)

	var glasses := Node3D.new()
	glasses.name = "Sunglasses"
	glasses.position = Vector3(0.0, 0.76, -0.33)
	_swimwear_root.add_child(glasses)
	for side in [-1.0, 1.0]:
		var lens := MeshInstance3D.new()
		var lens_mesh := SphereMesh.new()
		lens_mesh.radius = 0.09
		lens_mesh.height = 0.18
		lens.mesh = lens_mesh
		lens.scale = Vector3(1.2, 0.72, 0.34)
		lens.position.x = side * 0.13
		lens.material_override = _material(Color("#172638"))
		glasses.add_child(lens)

	var bridge := MeshInstance3D.new()
	var bridge_mesh := CapsuleMesh.new()
	bridge_mesh.radius = 0.018
	bridge_mesh.height = 0.12
	bridge.mesh = bridge_mesh
	bridge.rotation.z = deg_to_rad(90.0)
	bridge.material_override = _material(Color("#F4D36B"))
	glasses.add_child(bridge)

func set_swimming(enabled: bool) -> void:
	var changed := enabled != is_swimming
	is_swimming = enabled
	if is_instance_valid(_swimwear_root):
		_swimwear_root.visible = enabled
	# The beach outfit replaces the clothes; the head stays. Called every frame, so only
	# touch the detail nodes when the state actually changes.
	if changed:
		CharacterVisuals.set_clothing_visible(_character_detail_root, not enabled)

func _process(delta: float) -> void:
	if is_instance_valid(_camera):
		_camera.fov = _camera_feel.step(delta, _view_anim.fov_blend(), Vector2(velocity.x, velocity.z).length(), sprint_active and not ui_blocked and not is_dead, _is_sliding, is_on_floor(), velocity.y)
		if not is_external_view():
			_camera.position.y = _camera_feel.eye_height()
	for emote_key in EMOTE_CATALOG.IDS:
		if InputMap.has_action(EMOTE_CATALOG.action_name(emote_key)) and Input.is_action_just_pressed(EMOTE_CATALOG.action_name(emote_key)):
			play_emote(emote_key)
			break
	_motion_clock += delta
	if active_emote != "":
		_emote_clock += delta
		_update_emote_visual()
	elif is_instance_valid(_body_mesh):
		var movement_speed := Vector2(velocity.x, velocity.z).length()
		var moving := movement_speed > 0.35 and is_on_floor() and not _is_sliding
		_body_mesh.position.y = 0.9 + (absf(sin(_motion_clock * 10.0)) * 0.035 if moving else sin(_motion_clock * 1.8) * 0.012)
	var tp_armed := is_instance_valid(_tp_weapon) and not is_dead and active_emote.is_empty()
	var reload_weight := WEAPON_HOLD.reload_weight(_view_anim.reload_t)
	var presentation_pitch := pitch - reload_weight * 0.45
	var hold: Dictionary = {}
	if tp_armed:
		hold = WEAPON_HOLD.reload_hold_targets(_tp_weapon_info, presentation_pitch, reload_weight)
	CharacterMotionRig.animate(_motion_rig, _motion_clock, Vector2(velocity.x, velocity.z).length(), is_on_floor(), _is_sliding, active_emote, delta, hold)
	if is_instance_valid(_avatar):
		var flat_velocity := Vector3(velocity.x, 0.0, velocity.z)
		_avatar.visible = not is_instance_valid(_body_mesh) or _body_mesh.visible
		_avatar.update_pose(delta, flat_velocity.length(), global_transform.basis.inverse() * flat_velocity, is_on_floor(), _is_sliding, active_emote, tp_armed, reload_weight > 0.0)
	_tp_kick = move_toward(_tp_kick, 0.0, delta * 7.0)
	if is_instance_valid(_tp_weapon):
		_tp_weapon.visible = tp_armed and (third_person or _intro_left > 0.0)
		WEAPON_HOLD.place_mount(_tp_weapon, _tp_weapon.get_parent() as Node3D, _motion_rig, _tp_weapon_info, presentation_pitch, _tp_kick)
	_blaster_cooldown = maxf(0.0, _blaster_cooldown - delta)
	var on_floor_now := is_on_floor()
	if on_floor_now and not _prev_on_floor and _prev_fall_speed < -5.5 and not is_dead:
		SFX_BANK_PLAYER.play_recorded(self, "land", clampf(-14.0 + (-_prev_fall_speed - 5.5) * 0.8, -14.0, -5.0))
	_prev_on_floor = on_floor_now
	_prev_fall_speed = velocity.y
	var recoil_recovery: float = _feel.step(delta)
	if recoil_recovery > 0.0 and is_instance_valid(_camera) and not is_dead:
		pitch = clampf(pitch - recoil_recovery, deg_to_rad(-82.0), deg_to_rad(82.0))
		_camera.rotation.x = pitch
	_update_weapon_view(delta)
	# A raw mouse click on a HUD button must not fire: on desktop only shoot while the
	# mouse is captured. Touch devices fire through the on-screen FIRE button instead.
	var fire_input_allowed := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.is_touchscreen_available()
	if Input.is_action_pressed("fire") and _blaster_cooldown <= 0.0 and not arsenal_open and not ui_blocked and not combat_locked and fire_input_allowed:
		_fire_blaster()
	_update_camera_view(delta)


func toggle_third_person() -> void:
	set_third_person(not third_person)


func set_third_person(enabled: bool) -> void:
	third_person = enabled
	_intro_left = 0.0 # choosing a view always ends the intro


func is_external_view() -> bool:
	return third_person or _intro_left > 0.0


## Third-person / intro camera. The camera orbits the head and is pulled in by a ray so it never
## ends up inside a wall. The first-person viewmodel is hidden while the body is visible.
func _update_camera_view(delta: float) -> void:
	if not is_instance_valid(_camera):
		return
	var intro := _intro_left > 0.0
	if intro:
		_intro_left = maxf(0.0, _intro_left - delta)
	var external := third_person or intro
	if not external:
		if _view_was_external:
			_view_was_external = false
			_camera.cull_mask = 1
			_camera.position = Vector3(0.0, _camera_feel.eye_height(), -0.34)
			_camera.rotation = Vector3(pitch, 0.0, 0.0)
			if is_instance_valid(_blaster_model):
				_blaster_model.visible = not is_dead
		return
	_view_was_external = true
	_camera.cull_mask = 3
	if is_instance_valid(_blaster_model):
		_blaster_model.visible = false
	var yaw_offset := 0.0
	var shoulder := THIRD_PERSON_OFFSET.x
	var distance := THIRD_PERSON_OFFSET.z
	if intro:
		# Start in front of the character, then swing round behind it (smoothstep).
		var progress := 1.0 - _intro_left / INTRO_SECONDS
		var eased := progress * progress * (3.0 - 2.0 * progress)
		yaw_offset = lerpf(PI * 0.88, 0.0, eased)
		shoulder = lerpf(0.0, THIRD_PERSON_OFFSET.x, eased)
		distance = lerpf(THIRD_PERSON_OFFSET.z * 0.85, THIRD_PERSON_OFFSET.z, eased)
	var pivot := Vector3(0.0, 1.0 if _is_sliding else 1.5, 0.0)
	var arm := Basis(Vector3.UP, yaw_offset) * (Basis(Vector3.RIGHT, pitch) * Vector3(shoulder, THIRD_PERSON_OFFSET.y, distance))
	var desired := pivot + arm
	if is_inside_tree():
		var pivot_global := to_global(pivot)
		var desired_global := to_global(desired)
		var query := PhysicsRayQueryParameters3D.create(pivot_global, desired_global)
		query.exclude = [get_rid()]
		query.collision_mask = 1
		query.collide_with_areas = false
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var back := (pivot_global - desired_global).normalized()
			var clearance := maxf(0.0, pivot_global.distance_to(hit.position) - 0.25)
			var clear := pivot_global - back * clearance
			desired = to_local(clear)
	# Cover can compress the boom below the head radius. In that case render
	# the world alone so the close avatar cannot fill the screen.
	_camera.cull_mask = 1 if desired.distance_to(pivot) < 1.2 else 3
	_camera.position = desired
	_camera.rotation = Vector3(pitch, yaw_offset, 0.0)


func _weapon_aim_allowed() -> bool:
	return _aim_held and not arsenal_open and not ui_blocked and not is_dead and not _weapon_pose_locked()


## Drives the first-person weapon layer once per frame. The look rate comes from how much the
## view actually turned, so mouse, touch drag, gyro and recoil all sway the weapon the same way.
func _update_weapon_view(delta: float) -> void:
	if not is_instance_valid(_weapon_pivot):
		return
	if is_dead:
		_view_anim.reset()
		_weapon_pivot.transform = Transform3D.IDENTITY
		_look_primed = false
		return
	var look_rate := Vector2.ZERO
	if _look_primed and delta > 0.0:
		look_rate = Vector2(angle_difference(_prev_look.x, rotation.y), pitch - _prev_look.y) / delta
	_prev_look = Vector2(rotation.y, pitch)
	_look_primed = true
	if InputMap.has_action("reload") and Input.is_action_just_pressed("reload"):
		if active_emote != "":
			stop_emote() # reloading ends an emote
		request_reload()
	var move_input := Vector2.ZERO
	if not ui_blocked:
		move_input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var pose: Dictionary = _view_anim.step(delta, {
		"look_rate": look_rate,
		"speed": Vector2(velocity.x, velocity.z).length(),
		"vertical_speed": velocity.y,
		"on_floor": is_on_floor(),
		"sprinting": sprint_active and not ui_blocked,
		"sliding": _is_sliding,
		"aiming": _weapon_aim_allowed(),
		"move_input": move_input
	})
	_update_wall_pullback(delta)
	if is_instance_valid(_view_arms):
		# Aiming down the sights: the arms sink out of the sight picture instead of framing it.
		_view_arms.position = VIEWMODEL_ARMS.AIM_SINK * _view_anim.ads_eased()
		_view_arms.call("drive", _view_anim.reload_t, clampf(_view_anim.switch_t / maxf(_view_anim.switch_time, 0.01), 0.0, 1.0) if _view_anim.switch_t >= 0.0 else -1.0)
	_weapon_pivot.transform = VIEWMODEL_FX.wall_pose(_wall_blend) * WEAPON_VIEW_ANIM.pivot_transform(WEAPON_REST, pose)


## Read-only ray along the view axis: when a wall is close the weapon is pulled back and tipped up so it
## does not look like it is stuck in the wall (the viewmodel projection already stops it being cut).
## Visual only; it never changes collision, movement or any networked state.
func _update_wall_pullback(delta: float) -> void:
	var target := 0.0
	if _camera != null and _camera.is_inside_tree() and not is_external_view():
		var space := get_world_3d().direct_space_state
		var from := _camera.global_position
		var to := from - _camera.global_transform.basis.z * VIEWMODEL_FX.WALL_REACH
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.collision_mask = 1 # world only, same layer as the camera collision ray
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			target = VIEWMODEL_FX.wall_blend(from.distance_to(hit.position as Vector3))
	_wall_blend = move_toward(_wall_blend, target, delta * (7.0 if target > _wall_blend else 4.0))


## Plays the reload animation. There is no ammo system yet, so this is presentation only; firing
## is held back while the magazine swap plays. Returns false when a reload cannot start now.
func request_reload() -> bool:
	if is_dead or arsenal_open or ui_blocked or _intro_left > 0.0 or _weapon_pose_locked():
		return false
	var started := _view_anim.start_reload(WEAPON_CATALOG.reload_seconds(selected_weapon_id))
	if started:
		reload_requested.emit(selected_weapon_id)
	return started


func is_reloading() -> bool:
	return _view_anim.is_reloading()


func _weapon_pose_locked() -> bool:
	return (_weapon_equip_tween != null and _weapon_equip_tween.is_running()) or (_weapon_inspect_tween != null and _weapon_inspect_tween.is_running())


func play_emote(emote_id: String) -> void:
	if not EMOTE_CATALOG.is_valid(emote_id):
		return
	if active_emote == emote_id:
		stop_emote()
		return
	active_emote = emote_id
	_emote_clock = 0.0
	if is_instance_valid(_emote_music):
		_emote_music.stop()
	if emote_id == "griddy":
		_start_emote_music()
	var net := get_parent().get_node_or_null("OxenWarNet")
	if is_instance_valid(net) and net.is_authenticated:
		net.request_emote(emote_id)

func stop_emote() -> void:
	active_emote = ""
	_emote_clock = 0.0
	if is_instance_valid(_body_mesh):
		_body_mesh.rotation = Vector3.ZERO
		_body_mesh.position.y = 0.9
	if is_instance_valid(_emote_music):
		_emote_music.stop()
	var net := get_parent().get_node_or_null("OxenWarNet")
	if is_instance_valid(net) and net.is_authenticated:
		net.request_emote("")

func apply_remote_emote(emote_id: String) -> void:
	if emote_id == active_emote:
		return
	active_emote = EMOTE_CATALOG.sanitize(emote_id)
	_emote_clock = 0.0

func _update_emote_visual() -> void:
	if not is_instance_valid(_body_mesh):
		return
	var rate := 2.0
	var bounce_scale := 0.12
	var roll_scale := 0.24
	var pitch_scale := 0.12
	var turn_scale := 0.0
	match active_emote:
		"goofy":
			rate = 1.35
			bounce_scale = 0.08
			roll_scale = 0.34
			pitch_scale = 0.18
		"robot":
			rate = 1.8
			bounce_scale = 0.025
			roll_scale = 0.07
			pitch_scale = 0.035
			turn_scale = 0.28
		"wave":
			rate = 2.5
			bounce_scale = 0.035
			roll_scale = 0.06
			pitch_scale = 0.05
	var phase := _emote_clock * TAU * rate
	_body_mesh.position.y = 0.9 + absf(sin(phase)) * bounce_scale
	_body_mesh.rotation = Vector3(sin(phase * 0.5) * pitch_scale, sin(phase * 0.5) * turn_scale, sin(phase) * roll_scale)

func _start_emote_music() -> void:
	if not is_instance_valid(_emote_music):
		_emote_music = AudioStreamPlayer.new()
		_emote_music.name = "OriginalGriddyBeat"
		_emote_music.volume_db = -13.0
		_emote_music.bus = AUDIO_BUSES.bus_or_master(AUDIO_BUSES.MUSIC)
		add_child(_emote_music)
	_emote_music.stream = _make_emote_music()
	_emote_music.play()

func _make_emote_music() -> AudioStreamWAV:
	# Original, locally synthesized short dance beat; no sampled or copyrighted track.
	const sample_rate := 22050
	const beat_count := 4
	const beat_seconds := 0.32
	var sample_count := int(sample_rate * beat_count * beat_seconds)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)
	for i in range(sample_count):
		var t := float(i) / sample_rate
		var beat_phase := fposmod(t, beat_seconds)
		var beat_index := int(floor(t / beat_seconds))
		var kick_env := exp(-beat_phase * 18.0)
		var kick := sin(TAU * (78.0 - 28.0 * beat_phase) * beat_phase) * kick_env
		var hat_env := exp(-beat_phase * 75.0)
		var hat := sin(TAU * 7200.0 * t) * hat_env * 0.12
		var clap_phase := fposmod(t, beat_seconds * 2.0)
		var clap := (sin(TAU * 190.0 * t) + sin(TAU * 310.0 * t) * 0.4) * exp(-clap_phase * 24.0) * (0.22 if beat_index % 2 == 1 else 0.0)
		var bass := sin(TAU * [110.0, 110.0, 146.8, 98.0][beat_index % 4] * t) * 0.12
		var sample := clampf((kick * 0.55 + hat + clap + bass) * 0.65, -1.0, 1.0)
		bytes.encode_s16(i * 2, int(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = bytes
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = sample_count
	return stream

func set_arsenal_open(open: bool) -> void:
	arsenal_open = open
	if open:
		Input.action_release("fire")

## The camera that shows the player's own view (the spectate camera hands control back to it).
func view_camera() -> Camera3D:
	return _camera


## Stamina from the server snapshot (value and the exhausted lock). The server is the authority; the local
## prediction only fills the gaps between snapshots.
func apply_server_stamina(value: float, exhausted: bool) -> void:
	stamina_model.apply_server(value, exhausted)


## Health from the server: a drop makes the third-person body wince (the hurt face and flinch other players see).
func apply_server_health(value: float) -> void:
	if value < health - 0.5 and not is_dead and is_instance_valid(_avatar):
		_avatar.flinch(Vector3.ZERO, clampf((health - value) / 40.0, 0.4, 1.3))
	if value < health - 0.5 and active_emote != "":
		stop_emote() # a hit ends an emote
	health = value


func set_combat_dead(dead: bool) -> void:
	if dead == is_dead:
		return
	is_dead = dead
	# No hard cut of the view: dying lets the FOV and eye fade out, a respawn opens the view gently.
	if dead:
		_camera_feel.begin_death()
	else:
		_camera_feel.begin_respawn()
	if is_instance_valid(_avatar):
		_avatar.set_dead(dead)
	_aim_held = false
	for tween: Tween in [_weapon_equip_tween, _weapon_inspect_tween, _weapon_fire_tween]:
		if tween != null and tween.is_valid():
			tween.kill()
	_view_anim.reset()
	if is_instance_valid(_weapon_pivot):
		_weapon_pivot.transform = Transform3D.IDENTITY
	if is_instance_valid(_blaster_model):
		_blaster_model.visible = not dead
		_blaster_model.position = WEAPON_REST
		_blaster_model.rotation = Vector3.ZERO
		_blaster_model.scale = Vector3.ONE * VIEW_SCALE
	if not dead:
		_blaster_cooldown = 0.0


func set_selected_weapon(weapon_id: String) -> void:
	if not WEAPON_STATS.has(weapon_id) or selected_weapon_id == weapon_id:
		return
	selected_weapon_id = weapon_id
	_setup_blaster()
	_view_anim.start_switch()
	if is_instance_valid(_blaster_model):
		var target_position := WEAPON_REST
		_blaster_model.position = target_position + Vector3(0.0, -0.09, 0.08)
		_weapon_equip_tween = create_tween()
		_weapon_equip_tween.set_parallel(true)
		_weapon_equip_tween.tween_property(_blaster_model, "position", target_position, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_weapon_equip_tween.tween_property(_blaster_model, "rotation", Vector3.ZERO, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if is_instance_valid(_blaster_audio):
		WEAPON_AUDIO.prewarm(weapon_id)
		_blaster_audio.stream = make_weapon_stream(weapon_id)

## The skin chosen for each weapon (weapon id -> skin id, see weapon_skins.gd); missing means the standard look.
var weapon_skins: Dictionary = {}

func skin_for(weapon_id: String) -> String:
	return str(weapon_skins.get(weapon_id, ""))

## Puts a skin on a weapon. The weapon in hand is rebuilt at once when it is the one that changed.
func set_weapon_skin(weapon_id: String, skin_id: String) -> void:
	if skin_id.is_empty():
		weapon_skins.erase(weapon_id)
	else:
		weapon_skins[weapon_id] = skin_id
	if weapon_id == selected_weapon_id and is_instance_valid(_camera):
		_setup_blaster()

func _setup_blaster() -> void:
	if not is_instance_valid(_camera):
		return
	for tween: Tween in [_weapon_equip_tween, _weapon_inspect_tween, _weapon_fire_tween]:
		if tween != null and tween.is_valid():
			tween.kill()
	if is_instance_valid(_blaster_model):
		if _blaster_model.get_parent() != null:
			_blaster_model.get_parent().remove_child(_blaster_model)
		_blaster_model.queue_free()
	if not is_instance_valid(_weapon_pivot):
		_weapon_pivot = Node3D.new()
		_weapon_pivot.name = "WeaponPivot"
		_camera.add_child(_weapon_pivot)
	var weapon_data: Dictionary = WEAPON_CATALOG.data(selected_weapon_id)
	var weapon_color: Color = weapon_data.get("color", Color("#8CEEFF"))
	_blaster_model = WEAPON_MODEL.build(selected_weapon_id, weapon_color, skin_for(selected_weapon_id))
	_blaster_model.position = WEAPON_REST
	_blaster_model.scale = Vector3.ONE * VIEW_SCALE
	_blaster_model.visible = not is_dead
	# Arms are separate meshes riding on the weapon; both are drawn with the viewmodel projection
	# (fixed FOV, compressed depth) so they never clip walls and never change size with the camera FOV.
	_view_arms = VIEWMODEL_ARMS.attach(_blaster_model, CharacterVisuals.suit_color_for(cosmetic_outfit, cosmetic_color), Color("#1E2230"), str(weapon_data["class"]))
	VIEWMODEL_FX.apply(_blaster_model)
	_weapon_pivot.add_child(_blaster_model)
	var sight := _blaster_model.get_node_or_null("SightLine") as Node3D
	_view_anim.configure(str(weapon_data["class"]), str(weapon_data["reload"]), float(weapon_data.cooldown), (sight.position * VIEW_SCALE) if sight != null else Vector3(0.0, 0.05, 0.0), WEAPON_REST)
	_attach_tp_weapon()
	if not is_instance_valid(_blaster_audio):
		_blaster_audio = AudioStreamPlayer3D.new()
		_blaster_audio.name = "ArcadeWeaponAudio"
		_blaster_audio.volume_db = -7.0
		_blaster_audio.max_distance = 42.0
		_blaster_audio.unit_size = 9.0
		_blaster_audio.bus = AUDIO_BUSES.bus_or_master(AUDIO_BUSES.WEAPONS)
		_blaster_audio.stream = make_weapon_stream(selected_weapon_id)
		_camera.add_child(_blaster_audio)

## Builds the world-space copy of the weapon in the character's right hand. It is only drawn by the
## external (intro / third-person) camera; the first-person camera never sees render layer 2.
func _attach_tp_weapon() -> void:
	if is_instance_valid(_tp_weapon):
		_tp_weapon.get_parent().remove_child(_tp_weapon)
		_tp_weapon.queue_free()
		_tp_weapon = null
	if not is_instance_valid(_motion_rig):
		return
	var elbow := _motion_rig.get_node_or_null("ArmPivot_R/ElbowPivot") as Node3D
	if not is_instance_valid(elbow):
		return
	var weapon_data: Dictionary = WEAPON_CATALOG.data(selected_weapon_id)
	_tp_weapon = WEAPON_MODEL.build(selected_weapon_id, weapon_data.get("color", Color("#8CEEFF")), skin_for(selected_weapon_id))
	_tp_weapon_info = WEAPON_HOLD.measure(_tp_weapon, selected_weapon_id)
	_tp_weapon.scale = Vector3.ONE * WEAPON_HOLD.WEAPON_SCALE
	_tp_weapon.position = WEAPON_HOLD.GLOVE_LOCAL - (_tp_weapon_info.grip as Vector3) * WEAPON_HOLD.WEAPON_SCALE
	_set_visual_layer_recursive(_tp_weapon, 0 if is_instance_valid(_avatar) else 2)
	_tp_weapon.visible = false
	elbow.add_child(_tp_weapon)
	if is_instance_valid(_avatar):
		_avatar.set_weapon(selected_weapon_id, weapon_data.get("color", Color("#8CEEFF")), skin_for(selected_weapon_id))
		_set_visual_layer_recursive(_avatar, 2)


func _blaster_material(color: Color, metallic_value: float, emissive: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic_value
	material.roughness = 0.28
	if emissive:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.8
	return material

static func make_weapon_stream(weapon_id: String) -> AudioStreamWAV:
	# Layered original synthesis (crack, body, sub thump, mechanics, tail); see weapon_audio.gd.
	return WEAPON_AUDIO.stream(weapon_id, "own", 0)

func inspect_weapon() -> void:
	if not is_instance_valid(_blaster_model) or arsenal_open or is_dead or _weapon_pose_locked():
		return
	if _weapon_fire_tween != null and _weapon_fire_tween.is_running():
		_weapon_fire_tween.kill()
	_weapon_inspect_tween = create_tween()
	_weapon_inspect_tween.set_trans(Tween.TRANS_SINE)
	_weapon_inspect_tween.set_ease(Tween.EASE_IN_OUT)
	_weapon_inspect_tween.set_parallel(true)
	_weapon_inspect_tween.tween_property(_blaster_model, "rotation", Vector3(deg_to_rad(-24.0), deg_to_rad(32.0), deg_to_rad(18.0)), 0.28)
	_weapon_inspect_tween.tween_property(_blaster_model, "position", Vector3(0.20, -0.16, -0.42), 0.28)
	_weapon_inspect_tween.tween_property(_blaster_model, "scale", Vector3.ONE * 1.08, 0.28)
	_weapon_inspect_tween.chain().tween_interval(0.18)
	_weapon_inspect_tween.set_parallel(true)
	_weapon_inspect_tween.tween_property(_blaster_model, "rotation", Vector3.ZERO, 0.30)
	_weapon_inspect_tween.tween_property(_blaster_model, "position", Vector3(0.27, -0.24, -0.48), 0.30)
	_weapon_inspect_tween.tween_property(_blaster_model, "scale", Vector3.ONE, 0.30)


func _fire_blaster() -> void:
	if active_emote != "":
		stop_emote()
	if is_dead or not is_instance_valid(_camera) or _blaster_cooldown > 0.0 or _weapon_pose_locked() or _intro_left > 0.0 or _view_anim.is_reloading():
		return
	_blaster_cooldown = float(WEAPON_CATALOG.data(selected_weapon_id).get("cooldown", 0.24))
	_tp_kick = 1.0
	if is_instance_valid(_avatar):
		_avatar.fire()
	_view_anim.fire(1.0, 1.0 if randf() > 0.5 else -1.0)
	var origin := _camera.global_position
	var direction := -_camera.global_basis.z.normalized()
	var weapon_data: Dictionary = WEAPON_CATALOG.data(selected_weapon_id)
	if third_person:
		# Shoot from the head toward the point under the crosshair, not from the camera behind the body.
		var aim_end := origin + direction * float(weapon_data.get("range", 65.0))
		var aim_query := PhysicsRayQueryParameters3D.create(origin, aim_end)
		aim_query.exclude = [get_rid()]
		aim_query.collide_with_areas = false
		var aim_hit := get_world_3d().direct_space_state.intersect_ray(aim_query)
		var aim_point: Vector3 = aim_end if aim_hit.is_empty() else aim_hit.position
		origin = global_position + Vector3.UP * (0.9 if _is_sliding else 1.45)
		direction = (aim_point - origin).normalized()
	# Weapon feel: spread depends on movement and sustained fire, then the camera kicks up a little.
	var feel_profile: Dictionary = WEAPON_FEEL.profile(float(weapon_data.get("cooldown", 0.24)), float(weapon_data.get("range", 65.0)))
	var aiming_now := _aim_held and not arsenal_open and not ui_blocked
	var spread_now: float = _feel.spread_deg(feel_profile, WEAPON_FEEL.movement_multiplier(Vector2(velocity.x, velocity.z).length(), is_on_floor(), _is_sliding, aiming_now))
	# Online, the server rolls the spread (a client must not pick its own); this is the crosshair aim.
	var aim_direction := direction
	direction = WEAPON_FEEL.apply_spread(direction, spread_now)
	var endpoint := origin + direction * float(weapon_data.get("range", 65.0))
	var query := PhysicsRayQueryParameters3D.create(origin, endpoint)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		endpoint = hit.position
	var net: Node = get_parent().get_node_or_null("OxenWarNet")
	var online_fire: bool = is_instance_valid(net) and bool(net.get("is_authenticated"))
	var kick: Dictionary = _feel.fire(feel_profile, aiming_now, _recoil_scale)
	pitch = clampf(pitch + float(kick.pitch), deg_to_rad(-82.0), deg_to_rad(82.0))
	_camera.rotation.x = pitch
	rotate_y(float(kick.yaw))
	if online_fire:
		net.call("request_blaster_fire", selected_weapon_id, aim_direction, aiming_now)
	else:
		_show_blaster_beam(origin, endpoint)
		offline_shot.emit(origin, direction, selected_weapon_id)
	if is_instance_valid(_blaster_audio):
		# A different layered variant each shot, so repeated fire never sounds identical.
		_blaster_audio.stream = WEAPON_AUDIO.stream(selected_weapon_id, WEAPON_AUDIO.OWN, randi() % WEAPON_AUDIO.VARIANTS)
		_blaster_audio.pitch_scale = randf_range(0.985, 1.015)
		_blaster_audio.play()
	_show_muzzle_flash(weapon_data)

## A short flash at the end of the barrel; it is a child of the weapon so it moves with the recoil.
func _show_muzzle_flash(weapon_data: Dictionary) -> void:
	if not is_instance_valid(_blaster_model):
		return
	var muzzle := _blaster_model.get_node_or_null("Muzzle") as Node3D
	var flash := MeshInstance3D.new()
	flash.name = "MuzzleFlash"
	var flash_mesh := SphereMesh.new()
	var big := str(weapon_data["class"]) in ["shotgun", "break_action", "bolt"]
	flash_mesh.radius = 0.055 if big else 0.032
	flash_mesh.height = flash_mesh.radius * 2.0
	flash.mesh = flash_mesh
	flash.scale = Vector3(1.0, 1.0, 1.7)
	flash.material_override = _blaster_material(weapon_data.get("color", Color("#FFE7A3")), 0.0, true)
	flash.position = muzzle.position + Vector3(0.0, 0.0, -0.03) if muzzle != null else Vector3(0.0, 0.0, -0.5)
	_blaster_model.add_child(flash)
	get_tree().create_timer(0.05).timeout.connect(flash.queue_free)

func _show_blaster_beam(origin: Vector3, endpoint: Vector3) -> void:
	var beam := MeshInstance3D.new()
	beam.name = "BulletTracer"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.012, 0.012, 1.0)
	beam.mesh = mesh
	var material := StandardMaterial3D.new()
	var beam_color: Color = WEAPON_CATALOG.data(selected_weapon_id).get("color", Color("#35EFFF"))
	material.albedo_color = Color(beam_color.r, beam_color.g, beam_color.b, 0.92)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	material.emission = beam_color
	material.emission_energy_multiplier = 2.4
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.material_override = material
	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		beam.free()
		return
	scene.add_child(beam)
	beam.global_position = (origin + endpoint) * 0.5
	var up := Vector3.RIGHT if absf((endpoint - origin).normalized().dot(Vector3.UP)) > 0.97 else Vector3.UP
	beam.look_at(endpoint, up)
	beam.scale.z = maxf(0.05, origin.distance_to(endpoint))
	get_tree().create_timer(0.085).timeout.connect(beam.queue_free)

func _physics_process(delta: float) -> void:
	if is_dead or ui_blocked or movement_locked:
		velocity.x = 0.0
		velocity.z = 0.0
		sprint_active = false
		if not is_on_floor():
			velocity.y = CharacterMovement.apply_gravity(velocity.y, GRAVITY, event_gravity_scale, delta)
		move_and_slide()
		return
	if admin_fly_enabled:
		var fly_input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var fly_forward := -global_transform.basis.z
		var fly_right := global_transform.basis.x
		var fly_direction := (fly_right * fly_input.x + fly_forward * -fly_input.y).normalized()
		var vertical := float(Input.is_action_pressed("jump")) - float(Input.is_action_pressed("slide"))
		velocity = fly_direction * 14.0 + Vector3.UP * vertical * 10.0
		move_and_slide()
		return
	if event_speed_scale <= 0.0:
		velocity = Vector3.ZERO
		move_and_slide()
		return
	dash_cooldown = maxf(0.0, dash_cooldown - delta)
	dash_left = maxf(0.0, dash_left - delta)
	_jump_buffer_left = maxf(0.0, _jump_buffer_left - delta)

	if is_on_floor():
		_coyote_left = COYOTE_TIME
	else:
		_coyote_left = maxf(0.0, _coyote_left - delta)
		velocity.y = CharacterMovement.apply_gravity(velocity.y, GRAVITY, event_gravity_scale, delta)

	if Input.is_action_just_pressed("jump"):
		_jump_buffer_left = JUMP_BUFFER_TIME

	if Input.is_action_just_pressed("slide") and is_on_floor() and stamina >= SLIDE_STAMINA_COST and not _is_sliding:
		_set_sliding(true)
		slide_left = SLIDE_DURATION
		stamina -= SLIDE_STAMINA_COST

	if _is_sliding:
		slide_left = maxf(0.0, slide_left - delta)
		if slide_left <= 0.0 or Input.is_action_just_pressed("jump"):
			_set_sliding(false)

	if _jump_buffer_left > 0.0 and _coyote_left > 0.0 and stamina >= 8.0:
		_set_sliding(false)
		velocity.y = JUMP_VELOCITY
		stamina -= 8.0
		_jump_buffer_left = 0.0
		_coyote_left = 0.0

	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# An emote is a pose for standing still: moving, jumping, sliding or dashing ends it (same rule as the server).
	if active_emote != "" and EMOTE_CATALOG.is_interrupted(input_vector, is_on_floor(), _is_sliding, Input.is_action_pressed("jump") or Input.is_action_pressed("slide") or Input.is_action_pressed("dash") or dash_left > 0.0):
		stop_emote()
	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var direction := (right * input_vector.x + forward * -input_vector.y).normalized()
	if _reverse_movement:
		direction = -direction

	if dash_left > 0.0:
		_set_sliding(false)
		sprint_active = false
		velocity.x = _dash_direction.x * DASH_SPEED * event_speed_scale
		velocity.z = _dash_direction.z * DASH_SPEED * event_speed_scale
	else:
		# The same rules as the server body: forward input, rested player, drain, exhausted lock.
		sprint_active = not _is_sliding and stamina_model.can_sprint(Input.is_action_pressed("sprint"), input_vector)
		var target_speed := WALK_SPEED
		if _is_sliding:
			target_speed = SLIDE_SPEED
		elif sprint_active:
			target_speed = SPRINT_SPEED
		stamina_model.tick(delta, sprint_active, _is_sliding)

		target_speed *= event_speed_scale
		var next_horizontal := CharacterMovement.step_horizontal(Vector2(velocity.x, velocity.z), Vector2(direction.x, direction.z), target_speed, is_on_floor(), _is_sliding, active_event_ice(), delta)
		velocity.x = next_horizontal.x
		velocity.z = next_horizontal.y

	if Input.is_action_just_pressed("dash"):
		try_dash(direction)

	move_and_slide()
	set_swimming(MapWorldBuilder.in_swim_zone(swim_map_index, global_position))
	_update_footsteps(delta)

	if OS.has_feature("android"):
		apply_gyro(Input.get_gyroscope(), delta)

func _setup_footstep_audio() -> void:
	_footstep_player = AudioStreamPlayer3D.new()
	_footstep_player.name = "SurfaceFootstepAudio"
	_footstep_player.volume_db = -9.0
	_footstep_player.max_distance = 24.0
	_footstep_player.unit_size = 8.0
	_footstep_player.bus = AUDIO_BUSES.bus_or_master(AUDIO_BUSES.FOOTSTEPS)
	add_child(_footstep_player)

func _update_footsteps(delta: float) -> void:
	if not is_instance_valid(_footstep_player):
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if not is_on_floor() or _is_sliding or horizontal_speed < 1.25:
		_footstep_distance = 0.0
		return
	_footstep_distance += horizontal_speed * delta
	var step_distance := FOOTSTEPS.step_distance(horizontal_speed, WALK_SPEED)
	if _footstep_distance >= step_distance:
		_footstep_distance = 0.0
		_play_surface_footstep()

func _play_surface_footstep() -> void:
	var surface := FOOTSTEPS.detect(get_world_3d(), global_position, [get_rid()])
	_footstep_player.stream = FOOTSTEPS.stream(surface)
	_footstep_player.pitch_scale = randf_range(0.92, 1.08)
	_footstep_player.play()

func apply_server_slide(enabled: bool) -> void:
	_set_sliding(enabled) # the camera follows through CameraFeel (smoothed), not with a jump

func _set_sliding(enabled: bool) -> void:
	if _is_sliding == enabled:
		return
	_is_sliding = enabled
	if not is_instance_valid(_capsule) or not is_instance_valid(_collider) or not is_instance_valid(_body_mesh):
		return
	if enabled:
		_capsule.height = 1.0
		_collider.position.y = 0.5
		_body_mesh.scale.y = 0.56
		_body_mesh.position.y = 0.5
	else:
		_capsule.height = 1.8
		_collider.position.y = 0.9
		_body_mesh.scale.y = 1.0
		_body_mesh.position.y = 0.9

func try_dash(direction: Vector3 = Vector3.ZERO) -> void:
	if dash_cooldown > 0.0 or stamina < 20.0:
		return
	_set_sliding(false)
	_dash_direction = direction.normalized() if direction.length() > 0.1 else -global_transform.basis.z
	_dash_direction.y = 0.0
	_dash_direction = _dash_direction.normalized()
	dash_left = DASH_TIME
	dash_cooldown = DASH_COOLDOWN
	stamina -= 20.0

func set_admin_fly(enabled: bool) -> void:
	if not is_admin:
		return
	admin_fly_enabled = enabled
	if not enabled:
		velocity = Vector3.ZERO

func toggle_admin_hammer() -> void:
	if not is_admin:
		return
	admin_hammer_equipped = not admin_hammer_equipped
	if admin_hammer_equipped:
		_admin_hammer = Node3D.new()
		_admin_hammer.name = "AdminThorHammer"
		_admin_hammer.position = Vector3(0.48, -0.42, -0.82)
		_admin_hammer.rotation_degrees = Vector3(0, 0, -24)
		var handle := MeshInstance3D.new()
		var handle_mesh := CylinderMesh.new()
		handle_mesh.top_radius = 0.055
		handle_mesh.bottom_radius = 0.075
		handle_mesh.height = 0.9
		handle.mesh = handle_mesh
		var gold := StandardMaterial3D.new()
		gold.albedo_color = Color(0.72, 0.55, 0.27)
		gold.metallic = 0.8
		handle.material_override = gold
		_admin_hammer.add_child(handle)
		var head := MeshInstance3D.new()
		var head_mesh := BoxMesh.new()
		head_mesh.size = Vector3(0.72, 0.36, 0.42)
		head.mesh = head_mesh
		head.position.y = 0.42
		var silver := StandardMaterial3D.new()
		silver.albedo_color = Color(0.55, 0.72, 0.86)
		silver.metallic = 0.95
		silver.roughness = 0.2
		head.material_override = silver
		_admin_hammer.add_child(head)
		_camera.add_child(_admin_hammer)
	else:
		if is_instance_valid(_admin_hammer):
			_admin_hammer.queue_free()
		_admin_hammer = null

func add_score(points: int) -> void:
	score += points
	collected.emit(points)

func active_event_ice() -> bool:
	return event_speed_scale == 0.82

func apply_event(event_id: String) -> void:
	_reverse_movement = event_id == "REVERSE_PANIC"
	if is_instance_valid(_character_detail_root):
		var head := _character_detail_root.get_node_or_null("HeadPivot") as Node3D
		if head:
			head.scale = Vector3.ONE * (1.65 if event_id == "BIG_HEAD" else 1.0)
	if is_instance_valid(_avatar):
		_avatar.set_big_head(event_id == "BIG_HEAD")
	event_gravity_scale = 0.55 if event_id == "LOW_GRAVITY" else 1.0
	match event_id:
		"BONK_MODE":
			event_speed_scale = 1.3
		"NPC_MODE":
			event_speed_scale = 0.78
		"ICE_WORLD":
			event_speed_scale = 0.82
		"FREEZE_FRAME":
			event_speed_scale = 0.0
			velocity.x = 0.0
			velocity.z = 0.0
		_:
			event_speed_scale = 1.0

func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action("toggle_view") and event.is_action_pressed("toggle_view"):
		toggle_third_person()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_aim_held = event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_look(event.relative)
	elif event is InputEventScreenTouch and not event.pressed and event.index == _look_finger:
		_look_finger = -1
	elif event is InputEventScreenDrag:
		var viewport_size := get_viewport().get_visible_rect().size
		if event.position.x > viewport_size.x * 0.38 and _claim_look_finger(event.index):
			apply_touch_drag(event.relative, event.velocity.length())
	# Esc is handled by the HUD (pause menu), which also frees/captures the mouse.

func _apply_look(relative: Vector2) -> void:
	if ui_blocked:
		return
	# Mouse: the original path, now slowed down while zoomed in (ADS).
	var ads := _ads_look_scale()
	_turn_view(Vector2(-relative.x, -relative.y) * look_sensitivity * ads)

## Only one finger turns the view. The first finger that drags in the look area owns it until it
## lifts, so a second finger resting or sliding there cannot double the turn speed.
func _claim_look_finger(index: int) -> bool:
	if _look_finger == -1:
		_look_finger = index
	return _look_finger == index

## A finger drag on the right side of the screen. `speed` is the finger speed in viewport pixels per
## second (for the optional acceleration).
func apply_touch_drag(relative: Vector2, speed: float) -> void:
	if ui_blocked:
		return
	_turn_view(LOOK_CONTROL.touch_turn(relative, speed, look_sensitivity, touch_sensitivity, touch_acceleration, device_look_scale, _ads_look_scale()) * look_assist_scale)

## One frame of gyro aiming. Does nothing when gyro is off or the player cannot look (menus, defeat).
func apply_gyro(rate: Vector3, delta: float) -> void:
	if not gyro_enabled or ui_blocked or is_dead:
		return
	_turn_view(LOOK_CONTROL.gyro_turn(rate - gyro_bias, delta, look_sensitivity, gyro_sensitivity, _ads_look_scale(), gyro_invert_yaw, gyro_invert_pitch) * look_assist_scale)

## Where the player is looking: {"origin": Vector3, "direction": Vector3}, or {} before the camera exists.
func look_ray() -> Dictionary:
	if _camera == null or not _camera.is_inside_tree():
		return {}
	return {"origin": _camera.global_position, "direction": -_camera.global_transform.basis.z}

## 1.0 at the hip, down to the ADS setting when fully zoomed in.
func _ads_look_scale() -> float:
	return LOOK_CONTROL.ads_scale(ads_sensitivity, float(_view_anim.fov_blend()) if _view_anim != null else 0.0)

## Turns the view by (yaw, pitch) radians and keeps the pitch inside its limits.
func _turn_view(turn: Vector2) -> void:
	if turn == Vector2.ZERO:
		return
	rotate_y(turn.x)
	pitch = clampf(pitch + turn.y, deg_to_rad(-82.0), deg_to_rad(82.0))
	if is_instance_valid(_camera):
		_camera.rotation.x = pitch

## Reads the saved touch, gyro and ADS settings and works out this screen's look scale.
func load_input_settings() -> void:
	_recoil_scale = clampf(float(USER_SETTINGS_SCRIPT.read_value("gameplay", "recoil_scale", 1.0)), 0.0, 1.5)
	touch_sensitivity = USER_SETTINGS_SCRIPT.touch_sensitivity()
	touch_acceleration = USER_SETTINGS_SCRIPT.touch_acceleration()
	ads_sensitivity = USER_SETTINGS_SCRIPT.ads_sensitivity()
	gyro_enabled = USER_SETTINGS_SCRIPT.gyro_enabled()
	gyro_bias = USER_SETTINGS_SCRIPT.gyro_bias()
	gyro_sensitivity = USER_SETTINGS_SCRIPT.gyro_sensitivity()
	gyro_invert_yaw = USER_SETTINGS_SCRIPT.gyro_invert_yaw()
	gyro_invert_pitch = USER_SETTINGS_SCRIPT.gyro_invert_pitch()
	device_look_scale = LOOK_CONTROL.device_scale(float(DisplayServer.screen_get_dpi()), Vector2(DisplayServer.window_get_size())) if DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") else 1.0

## The on-screen AIM button: toggles aiming down sights (touch has no right mouse button).
func set_touch_aim(enabled: bool) -> void:
	_aim_held = enabled and not is_dead

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.65
	return material
