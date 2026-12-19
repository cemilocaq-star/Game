extends Node3D
## A real skinned skeleton (KayKit Adventurers rig and clips, CC0) wearing the modern soldier bodies built by
## soldier_builder.gd, used for every player model seen in third person. Lower body and full-body states (idle, walk, run, strafe, jump,
## death, emotes) come from one AnimationPlayer; while a weapon is held, a second AnimationPlayer plays
## an upper-body-only aiming / reload / shoot layer on top, so legs keep running while arms aim.
##
## The model faces +Z in its own file, so it is turned half a circle to face -Z like everything else here.
## Feet are at y = 0 and the figure is scaled to HEIGHT metres.

const WEAPON_MODEL := preload("res://scripts/weapon_model.gd")
const WEAPON_HOLD := preload("res://scripts/weapon_hold.gd")
const SOLDIER := preload("res://scripts/soldier_builder.gd")
const FACE := preload("res://scripts/face_expression.gd")
const FACE_RIG := preload("res://scripts/face_rig.gd")

## The skeleton and all 76 clips come from this one file; its fantasy meshes are replaced by the soldier body.
const RIG_FILE := "res://assets/characters/kaykit/Rogue.glb"
## "Models" are the soldier looks (operator, scout, neon, ghost, vanguard, sentinel).
const MODELS := SOLDIER.LOOKS
const OUTFIT_MODELS := SOLDIER.OUTFIT_LOOKS
const HEIGHT := 1.78
const WEAPON_SCALE := 0.85
## Handslot bone frame -> weapon frame (weapon barrel is -Z; the bone's X axis points along the forearm line
## when aiming, measured from the 2H_Ranged_Aiming clip).
const WEAPON_ROTATION := Vector3(0.0, -PI / 2.0, 0.0)

const LOOPED := ["Idle", "Walking_A", "Walking_B", "Walking_Backwards", "Running_A", "Running_B", "Running_Strafe_Left",
	"Running_Strafe_Right", "Jump_Idle", "2H_Ranged_Aiming", "Cheer", "Spellcast_Raise", "Block", "Unarmed_Idle",
	"Interact", "Use_Item", "Throw", "Dodge_Left", "Dodge_Right", "Spellcasting", "Sit_Floor_Idle"]
const HELD_AT_END := ["Death_A", "Death_B"]
const UPPER_BONES := ["spine", "chest", "upperarm.l", "lowerarm.l", "wrist.l", "hand.l", "handslot.l",
	"upperarm.r", "lowerarm.r", "wrist.r", "hand.r", "handslot.r", "head"]
## Emote id -> {clip, speed, spin, sway, snap}. Clips are KayKit's; spin/sway/snap are extra root motion.
const EMOTE_CLIPS := {
	"griddy": {"clip": "Dodge_Left", "alt": "Dodge_Right", "speed": 1.0, "bob": 0.05},
	"goofy": {"clip": "Throw", "speed": 1.3, "sway": 0.28},
	"robot": {"clip": "Block", "speed": 1.0, "snap": 0.5},
	"wave": {"clip": "Spellcast_Raise", "speed": 1.0},
	"salute": {"clip": "Interact", "speed": 0.8},
	"clap": {"clip": "Use_Item", "speed": 1.4},
	"flex": {"clip": "Unarmed_Idle", "speed": 1.0, "bob": 0.03},
	"spin": {"clip": "Cheer", "speed": 1.0, "spin": 2.4},
	"defeat": {"clip": "Sit_Floor_Idle", "speed": 1.0},
}
const BLEND := 0.18
const BIG_HEAD_SCALE := 1.65

var model_name := ""
var skeleton: Skeleton3D
var lower: AnimationPlayer
var upper: AnimationPlayer
var weapon_mount: Node3D
var _model_root: Node3D
var _spin_root: Node3D
var _weapon_attachment: BoneAttachment3D
var _weapon_id := ""
var _weapon_skin := ""
var _clip := ""
var _upper_clip := ""
var _emote := ""
var _emote_clock := 0.0
var _dead := false
var _ring: MeshInstance3D
var _animation_scale := 1.0
var face = FACE_RIG.new()
var _hurt_left := 0.0
var _shoot_left := 0.0
var _startle_left := 0.0
var _air_time := 0.0
var _land_left := 0.0
var _running_face := false
var _anim_interval := 0.0
var _anim_pending := 0.0


static func model_for_outfit(outfit_id: String) -> String:
	return SOLDIER.look_for_outfit(outfit_id)


## Builds the figure. Returns false when the model could not be loaded (callers keep their old visuals).
func build(outfit_id: String, team_color: Color = Color.WHITE) -> bool:
	model_name = model_for_outfit(outfit_id)
	var scene := load(RIG_FILE) as PackedScene
	if scene == null:
		return false
	_spin_root = Node3D.new()
	_spin_root.name = "SpinRoot"
	add_child(_spin_root)
	_model_root = scene.instantiate() as Node3D
	_model_root.name = "Model"
	_model_root.rotation.y = PI
	_spin_root.add_child(_model_root)
	skeleton = _first_skeleton(_model_root)
	if skeleton == null:
		return false
	_hide_props(_model_root)
	SOLDIER.build(skeleton, outfit_id, team_color)
	face.bind(skeleton, model_name)
	_fit_height()
	if not _setup_animation():
		return false
	_add_team_ring(team_color)
	play_base("Idle", 1.0, true)
	return true


func _first_skeleton(root: Node) -> Skeleton3D:
	var found := root.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


## Held items baked into the character file (swords, crossbows, shields) are hidden; weapons come from the game.
func _hide_props(root: Node) -> void:
	for attachment in root.find_children("*", "BoneAttachment3D", true, false):
		var bone := str((attachment as BoneAttachment3D).bone_name)
		if bone.begins_with("handslot") or bone.begins_with("hand"):
			(attachment as Node3D).visible = false


func _fit_height() -> void:
	var head := skeleton.find_bone("head")
	var rest_head := skeleton.get_bone_global_rest(head).origin.y if head >= 0 else 1.23
	var model_height := rest_head + 0.30 ## the head bone is at the neck; add the head
	_animation_scale = HEIGHT / maxf(model_height, 0.5)
	_model_root.scale = Vector3.ONE * _animation_scale


func _setup_animation() -> bool:
	# The rig file carries the clips; its AnimationPlayer drives the soldier parts through the bone attachments.
	var source_player := _first_player(_model_root)
	if source_player == null:
		return false
	lower = source_player
	return _finish_players()


func _root_node_for(player: AnimationPlayer) -> NodePath:
	## Tracks are written relative to the model's root ("Rig/Skeleton3D:bone"). The player sits under the same root.
	return player.get_path_to(_model_root)


func _first_player(root: Node) -> AnimationPlayer:
	var found := root.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null


func _finish_players() -> bool:
	if not lower.has_animation("Idle"):
		return false
	for clip_name in LOOPED:
		if lower.has_animation(clip_name):
			lower.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR
	for clip_name in HELD_AT_END:
		if lower.has_animation(clip_name):
			lower.get_animation(clip_name).loop_mode = Animation.LOOP_NONE
	lower.playback_default_blend_time = BLEND
	# Upper-body layer: same clips with every non-upper-body track removed.
	upper = AnimationPlayer.new()
	upper.name = "UpperBodyPlayer"
	lower.get_parent().add_child(upper)
	upper.root_node = lower.root_node
	var upper_library := AnimationLibrary.new()
	for clip_name in ["2H_Ranged_Aiming", "2H_Ranged_Reload", "2H_Ranged_Shoot"]:
		if lower.has_animation(clip_name):
			var filtered := lower.get_animation(clip_name).duplicate() as Animation
			for index in range(filtered.get_track_count() - 1, -1, -1):
				var bone := str(filtered.track_get_path(index)).get_slice(":", 1)
				if not UPPER_BONES.has(bone):
					filtered.remove_track(index)
			filtered.loop_mode = Animation.LOOP_LINEAR if clip_name == "2H_Ranged_Aiming" else Animation.LOOP_NONE
			upper_library.add_animation(clip_name, filtered)
	upper.add_animation_library("", upper_library)
	upper.playback_default_blend_time = 0.12
	return true


func _add_team_ring(team_color: Color) -> void:
	_ring = MeshInstance3D.new()
	_ring.name = "TeamRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.50
	torus.outer_radius = 0.58
	# The default torus is 64 x 32 = 4096 triangles for a thin ring seen from far away; 28 x 6 reads the same.
	torus.rings = 28
	torus.ring_segments = 6
	_ring.mesh = torus
	var material := StandardMaterial3D.new()
	material.albedo_color = team_color
	material.emission_enabled = true
	material.emission = team_color
	material.emission_energy_multiplier = 0.8
	_ring.material_override = material
	_ring.visibility_range_end = FACE.LOD_FAR # a few pixels beyond that
	_ring.position.y = 0.03
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func set_team_color(color: Color) -> void:
	SOLDIER.set_team_color(skeleton, color)
	if _ring != null and _ring.material_override is StandardMaterial3D:
		var material := _ring.material_override as StandardMaterial3D
		material.albedo_color = color
		material.emission = color


func play_base(clip_name: String, speed: float = 1.0, instant: bool = false) -> void:
	if lower == null or not lower.has_animation(clip_name):
		return
	if clip_name != _clip:
		_clip = clip_name
		lower.play(clip_name, 0.0 if instant else -1.0, speed)
	else:
		lower.speed_scale = speed


func _play_upper(clip_name: String) -> void:
	if upper == null:
		return
	if clip_name.is_empty():
		if not _upper_clip.is_empty():
			upper.stop()
			_upper_clip = ""
		return
	if clip_name != _upper_clip and upper.has_animation(clip_name):
		_upper_clip = clip_name
		upper.play(clip_name)


## Held weapon, attached to the right hand slot. Pass "" to put it away.
func set_weapon(weapon_id: String, color: Color, skin_id: String = "") -> void:
	if weapon_id == _weapon_id and skin_id == _weapon_skin and (weapon_id.is_empty() or is_instance_valid(weapon_mount)):
		return
	_weapon_id = weapon_id
	_weapon_skin = skin_id
	if is_instance_valid(weapon_mount):
		weapon_mount.free()
	weapon_mount = null
	if weapon_id.is_empty() or skeleton == null:
		return
	if _weapon_attachment == null:
		_weapon_attachment = BoneAttachment3D.new()
		_weapon_attachment.name = "RightHandSlot"
		_weapon_attachment.bone_name = "handslot.r"
		skeleton.add_child(_weapon_attachment)
	var body := WEAPON_MODEL.build(weapon_id, color, skin_id)
	var info: Dictionary = WEAPON_HOLD.measure(body, weapon_id)
	weapon_mount = Node3D.new()
	weapon_mount.name = "HeldWeapon"
	var local_scale := WEAPON_SCALE / maxf(_animation_scale, 0.001)
	body.scale = Vector3.ONE * local_scale
	body.position = -(info.grip as Vector3) * local_scale
	# The body's shadow grounds the figure; the gun's would add a draw per part and per shadow split.
	for part: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	weapon_mount.add_child(body)
	_muzzle_point = body.position + Vector3(0.0, 0.0, (info.aabb as AABB).position.z * local_scale)
	weapon_mount.basis = Basis.from_euler(WEAPON_ROTATION)
	_weapon_attachment.add_child(weapon_mount)


## Third-person firing feedback: the weapon kicks back along its barrel, the shoulders rock, a muzzle flash shows.
const KICK_DECAY := 9.0
## Landing: after this long in the air the body absorbs the landing (the whole body dips and leans, then recovers).
const LAND_MIN_AIR := 0.3
const LAND_DIP_MAX := 0.11
const LAND_RECOVER_RATE := 9.0
## The body follows the landing impulse in a few frames (never in one).
const LAND_ATTACK_RATE := 28.0
const LEAN_RATE := 10.0
const IDLE_SWAY := 0.014
const FLINCH_DECAY := 5.0
const SPRINT_SPEED := 7.0 ## above this an armed body carries the weapon low instead of aiming
var _kick := 0.0
var _flinch := 0.0
var _flinch_side := 1.0
var _carry := 0.0
## Body language that eases in and out (frame-rate independent) instead of following the raw speed:
## the forward lean while running, the knees-bend after a landing, and a slow weight shift while standing.
var _run_lean := 0.0
var _land_dip := 0.0
var _land_impulse := 0.0
var _was_grounded := true
var _body_air := 0.0
var _idle_clock := 0.0
var _flash: MeshInstance3D = null
var _flash_left := 0.0
var _muzzle_point := Vector3.ZERO ## barrel end in the weapon mount's frame


## A bullet landed: the upper body snaps back and to the side for a moment. `from_local` is the direction the
## shot came from in the body frame (x right, z back); a zero vector flinches straight back.
func flinch(from_local: Vector3 = Vector3.ZERO, strength: float = 1.0) -> void:
	if _dead:
		return
	_hurt_left = FACE.HURT_SECONDS
	_flinch = clampf(strength, 0.2, 1.5)
	_flinch_side = signf(from_local.x) if absf(from_local.x) > 0.05 else (1.0 if randf() > 0.5 else -1.0)


func _muzzle_flash() -> void:
	if not is_instance_valid(weapon_mount):
		return
	if not is_instance_valid(_flash) or _flash.get_parent() != weapon_mount:
		_flash = MeshInstance3D.new()
		_flash.name = "MuzzleFlash"
		var quad := SphereMesh.new()
		quad.radius = 0.12
		quad.height = 0.24
		_flash.mesh = quad
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.82, 0.38)
		material.emission_enabled = true
		material.emission = Color(1.0, 0.7, 0.25)
		material.emission_energy_multiplier = 3.0
		_flash.material_override = material
		_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flash.scale = Vector3(1.0, 1.0, 1.8)
		weapon_mount.add_child(_flash)
		_flash.position = _muzzle_point
	_flash.visible = true
	_flash_left = 0.06


func fire() -> void:
	_kick = 1.0
	_shoot_left = 0.6
	_muzzle_flash()
	if _upper_clip == "2H_Ranged_Aiming" and upper.has_animation("2H_Ranged_Shoot"):
		upper.play("2H_Ranged_Shoot")
		upper.queue("2H_Ranged_Aiming")


func set_dead(dead: bool) -> void:
	if dead == _dead:
		return
	_dead = dead
	if dead:
		_hurt_left = 0.0
		_land_left = 0.0
		_air_time = 0.0
	else:
		startle()
	if dead:
		_play_upper("")
		_emote = ""
		_clip = ""
		play_base("Death_A", 1.0)
	else:
		_clip = ""
		play_base("Idle", 1.0, true)


## Which clip a movement state needs: `local_velocity` is the ground velocity in the body's frame (x = right, z = back).
static func movement_clip(speed: float, local_velocity: Vector3, grounded: bool, sliding: bool) -> Dictionary:
	if not grounded:
		return {"clip": "Jump_Idle", "speed": 1.0}
	if sliding:
		return {"clip": "Running_B", "speed": 1.0}
	if speed < 0.35:
		return {"clip": "Idle", "speed": 1.0}
	var forward := -local_velocity.z
	var side := local_velocity.x
	var run_speed := clampf(speed / 5.5, 0.6, 1.5)
	if absf(side) > absf(forward) * 1.2 and speed > 1.0:
		return {"clip": "Running_Strafe_Right" if side > 0.0 else "Running_Strafe_Left", "speed": run_speed}
	if forward < -0.25 * speed:
		return {"clip": "Walking_Backwards", "speed": clampf(speed / 2.6, 0.7, 1.4)}
	if speed < 2.6:
		return {"clip": "Walking_A", "speed": clampf(speed / 1.9, 0.7, 1.4)}
	return {"clip": "Running_A", "speed": run_speed}


## Called every frame by the owner. `velocity_local` is world velocity rotated into the body frame.
func update_pose(delta: float, speed: float, velocity_local: Vector3, grounded: bool, sliding: bool, emote_id: String, armed: bool, reloading: bool) -> void:
	if skeleton == null:
		return
	# The face looks at the ground speed only: a fall or a landing must not read as sprinting.
	_update_face(delta, emote_id, grounded, Vector2(velocity_local.x, velocity_local.z).length())
	if _anim_interval > 0.0:
		_anim_pending += delta
		if _anim_pending >= _anim_interval:
			_advance_animation()
	if _dead:
		return
	var emote := emote_id if EMOTE_CLIPS.has(emote_id) else ""
	if not emote.is_empty():
		if emote != _emote:
			_emote = emote
			_emote_clock = 0.0
		_emote_clock += delta
		_play_upper("")
		var plan: Dictionary = EMOTE_CLIPS[emote]
		var clip_name: String = plan.clip
		if plan.has("alt") and int(_emote_clock / 0.45) % 2 == 1:
			clip_name = plan.alt
		play_base(clip_name, float(plan.get("speed", 1.0)))
		# Repeat one-shot clips for as long as the emote lasts.
		if lower.current_animation == "" or (not lower.is_playing() and lower.has_animation(clip_name)):
			lower.play(clip_name, 0.0, float(plan.get("speed", 1.0)))
		var phase := _emote_clock * TAU
		_spin_root.rotation.y = fmod(_emote_clock * float(plan.get("spin", 0.0)) * TAU * 0.5, TAU) if plan.has("spin") else _snap_yaw(float(plan.get("snap", 0.0)), phase)
		_spin_root.rotation.z = sin(phase * 0.6) * float(plan.get("sway", 0.0))
		_spin_root.position.y = absf(sin(phase * 1.2)) * float(plan.get("bob", 0.0))
		# An emote starts from an upright body: no lean or landing dip left over from the move before it.
		_spin_root.rotation.x = 0.0
		_run_lean = 0.0
		_land_dip = 0.0
		_land_impulse = 0.0
		_was_grounded = grounded
		_body_air = 0.0
		return
	if not _emote.is_empty():
		_emote = ""
		_clip = ""
	var plan_move := movement_clip(speed, velocity_local, grounded, sliding)
	play_base(str(plan_move.clip), float(plan_move.speed))
	# Sprinting with a weapon: no aim layer, the run clip carries the arms and the weapon is held low.
	var sprinting := armed and grounded and not sliding and speed > SPRINT_SPEED and velocity_local.z < -0.5 * speed and not reloading
	_carry = move_toward(_carry, 1.0 if sprinting else 0.0, delta * 6.0)
	if armed and is_instance_valid(weapon_mount):
		if reloading:
			_play_upper("2H_Ranged_Reload")
		elif sprinting and _kick < 0.05:
			_play_upper("")
		else:
			_play_upper("2H_Ranged_Aiming")
		if not reloading and _upper_clip == "2H_Ranged_Reload":
			_upper_clip = ""
	else:
		_play_upper("")
	_kick = move_toward(_kick, 0.0, delta * KICK_DECAY)
	_flinch = move_toward(_flinch, 0.0, delta * FLINCH_DECAY)
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0 and is_instance_valid(_flash):
			_flash.visible = false
	# Body language on top of the clips: forward lean while running, rock back on every shot, flinch on a hit.
	var run_amount := clampf((speed - 2.5) / 5.0, 0.0, 1.0) if grounded and not sliding else 0.0
	var lean_target := -0.10 * run_amount * (1.0 if velocity_local.z < 0.0 else -0.5)
	_run_lean = lerpf(_run_lean, lean_target, 1.0 - exp(-LEAN_RATE * maxf(delta, 0.0)))
	# Landing: remember how long the body was in the air and dip when it touches down.
	if grounded:
		if not _was_grounded:
			_land_impulse = landing_dip(_body_air)
		_body_air = 0.0
	else:
		_body_air += delta
	_was_grounded = grounded
	_land_impulse = lerpf(_land_impulse, 0.0, 1.0 - exp(-LAND_RECOVER_RATE * maxf(delta, 0.0)))
	_land_dip = lerpf(_land_dip, _land_impulse, 1.0 - exp(-LAND_ATTACK_RATE * maxf(delta, 0.0)))
	# A slow weight shift while standing still (the clip itself only breathes).
	_idle_clock += delta
	var idle_amount := 1.0 - clampf(speed / 1.5, 0.0, 1.0) if grounded and not sliding else 0.0
	_spin_root.position = Vector3(0.0, -_land_dip, 0.0)
	_spin_root.rotation = Vector3(
		_run_lean + 0.05 * _kick + 0.22 * _flinch + 1.6 * _land_dip,
		0.0,
		0.18 * _flinch * _flinch_side + sin(_idle_clock * 0.9) * IDLE_SWAY * idle_amount)
	if is_instance_valid(weapon_mount):
		weapon_mount.visible = armed
		# Kick along the barrel (weapon frame -Z points forward) and a little muzzle climb; the carry pose
		# tips the barrel down and across the body.
		var barrel := weapon_mount.basis * Vector3(0, 0, -1)
		weapon_mount.position = -barrel.normalized() * _kick * 0.045 / maxf(_animation_scale, 0.001)
		var carry_tilt := Basis.from_euler(Vector3(0.0, 0.0, 0.0))
		weapon_mount.basis = Basis.from_euler(WEAPON_ROTATION) * Basis(Vector3.RIGHT, -0.12 * _kick + 0.55 * _carry) * carry_tilt


## How far the body dips (metres) when it lands after `air_seconds` in the air: nothing for a hop, up to
## LAND_DIP_MAX for a long fall.
static func landing_dip(air_seconds: float) -> float:
	if air_seconds < LAND_MIN_AIR:
		return 0.0
	return minf(LAND_DIP_MAX, 0.03 + (air_seconds - LAND_MIN_AIR) * 0.12)


## Picks the face for the current state (hurt, shooting, cheering or sulking in an emote, knocked out, running,
## jumping, falling, landing). Everything comes from state the network already syncs (health, dead, grounded,
## emote, shots, speed), so every client shows the same face for the same soldier.
func _update_face(delta: float, emote_id: String, grounded: bool = true, speed: float = 0.0) -> void:
	_hurt_left = maxf(0.0, _hurt_left - delta)
	_shoot_left = maxf(0.0, _shoot_left - delta)
	_startle_left = maxf(0.0, _startle_left - delta)
	_land_left = maxf(0.0, _land_left - delta)
	if grounded:
		if _air_time >= FACE.LAND_MIN_AIR and not _dead:
			_land_left = FACE.LAND_SECONDS * clampf(_air_time / 0.8, 1.0, 1.8)
		_air_time = 0.0
	else:
		_air_time += delta
	_running_face = FACE.running_with_hysteresis(_running_face, speed) and grounded
	var expression: String = FACE.choose({
		"dead": _dead, "hurt_left": _hurt_left, "air_seconds": _air_time, "startle_left": _startle_left, "land_left": _land_left,
		"cheering": EMOTE_CLIPS.has(emote_id) and emote_id != "defeat", "sulking": emote_id == "defeat",
		"shooting": _shoot_left > 0.0, "running": _running_face,
	})
	face.update(delta, expression)


## Face level of detail for the current camera distance (metres): nothing drawn far away, fewer updates in between.
func set_face_distance(distance: float, low_quality: bool = false) -> void:
	var lod: Dictionary = FACE.lod(distance, low_quality, face.has_detail())
	face.set_lod(bool(lod.detail), float(lod.interval))
	# The body's mesh LOD chain steps down together with the face on low quality.
	SOLDIER.set_lod_scale(skeleton, FACE.LOD_LOW_SCALE if low_quality else 1.0)


## How often the body's clips need to advance for a figure this far away (seconds; 0 = every frame). Follows the
## face's distance limits, so both levels of detail step down together.
static func animation_interval(distance: float, behind_camera: bool, low_quality: bool) -> float:
	var scale := FACE.LOD_LOW_SCALE if low_quality else 1.0
	if behind_camera and distance > 8.0:
		return 1.0 / 8.0
	if distance <= FACE.LOD_NEAR * 1.5 * scale:
		return 0.0
	if distance <= FACE.LOD_FAR * scale:
		return 1.0 / 20.0
	return 1.0 / 10.0


## Body animation level of detail: with an interval above zero the clips are advanced by hand that often.
## Call update_pose as usual; it keeps the time.
func set_animation_interval(interval: float) -> void:
	if lower == null or is_equal_approx(interval, _anim_interval):
		return
	_advance_animation() # nothing is lost when switching back to every frame
	_anim_interval = interval
	var mode := AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if interval > 0.0 else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	lower.callback_mode_process = mode
	upper.callback_mode_process = mode


func _advance_animation() -> void:
	if _anim_pending <= 0.0:
		return
	lower.advance(_anim_pending)
	if upper.is_playing():
		upper.advance(_anim_pending)
	_anim_pending = 0.0


## The BIG_HEAD event: the head bone carries the skinned head and, through its attachment, the face.
func set_big_head(enabled: bool) -> void:
	var head := skeleton.find_bone("head") if skeleton != null else -1
	if head >= 0:
		skeleton.set_bone_pose_scale(head, skeleton.get_bone_rest(head).basis.get_scale() * (BIG_HEAD_SCALE if enabled else 1.0))


## A short surprised face (also shown when a player respawns).
func startle(seconds: float = FACE.STARTLE_SECONDS) -> void:
	_startle_left = seconds


func _snap_yaw(amount: float, phase: float) -> float:
	## Stepped, robot-like turning: the yaw holds, then jumps.
	if amount <= 0.0:
		return 0.0
	return roundf(sin(phase * 0.5) * 2.0) / 2.0 * amount
