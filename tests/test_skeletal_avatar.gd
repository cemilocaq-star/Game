extends SceneTree

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const SOLDIER := preload("res://scripts/soldier_builder.gd")
const REMOTE := preload("res://scripts/oxenwar_remote_player.gd")
const CATALOG := preload("res://scripts/emote_catalog.gd")
const PLAYER := preload("res://scripts/player.gd")

var failures: Array[String] = []

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	# Movement state -> clip choice.
	_check(AVATAR.movement_clip(0.0, Vector3.ZERO, true, false).clip == "Idle", "standing still plays Idle")
	_check(AVATAR.movement_clip(1.5, Vector3(0, 0, -1.5), true, false).clip == "Walking_A", "slow forward walk")
	_check(AVATAR.movement_clip(6.0, Vector3(0, 0, -6.0), true, false).clip == "Running_A", "fast forward run")
	_check(AVATAR.movement_clip(4.0, Vector3(4.0, 0, 0), true, false).clip == "Running_Strafe_Right", "strafe right")
	_check(AVATAR.movement_clip(4.0, Vector3(-4.0, 0, 0), true, false).clip == "Running_Strafe_Left", "strafe left")
	_check(AVATAR.movement_clip(2.0, Vector3(0, 0, 2.0), true, false).clip == "Walking_Backwards", "backwards")
	_check(AVATAR.movement_clip(5.0, Vector3(0, 0, -5.0), false, false).clip == "Jump_Idle", "airborne")
	# Every emote in the shared catalog has a skeletal clip.
	for id in CATALOG.IDS:
		_check(AVATAR.EMOTE_CLIPS.has(id), "emote %s has a skeletal clip" % id)
	var seen_models: Dictionary = {}
	for outfit in ["outfit_default", "outfit_runner", "outfit_neon", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel", "outfit_unknown_x"]:
		seen_models[AVATAR.model_for_outfit(outfit)] = true
	_check(seen_models.size() >= 4, "outfits map to several different characters, got %d" % seen_models.size())
	for model_name in AVATAR.MODELS:
		await _check_model(model_name)
	await _check_remote_player()
	await _check_detail_levels()
	if failures.is_empty():
		print("PASS: skeletal avatars load, animate, hold weapons and replace the procedural body on remote players")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _outfit_for(model_name: String) -> String:
	for outfit in AVATAR.OUTFIT_MODELS:
		if AVATAR.OUTFIT_MODELS[outfit] == model_name:
			return outfit
	return "outfit_default"

func _check_model(model_name: String) -> void:
	var avatar := AVATAR.new()
	root.add_child(avatar)
	var outfit := _outfit_for(model_name)
	_check(avatar.build(outfit, Color.RED), "%s builds" % model_name)
	if avatar.skeleton == null:
		avatar.queue_free()
		return
	_check(avatar.model_name == model_name, "%s chosen for %s, got %s" % [model_name, outfit, avatar.model_name])
	# Firing, hits, sprinting and team colour.
	avatar.set_weapon("assault_rifle", Color.WHITE, "")
	avatar.update_pose(0.1, 0.0, Vector3.ZERO, true, false, "", true, false)
	avatar.fire()
	_check(is_instance_valid(avatar._flash) and avatar._flash.visible and avatar._kick > 0.9, "%s shows a muzzle flash and kicks on fire" % model_name)
	var rest_pos: Vector3 = avatar.weapon_mount.position
	avatar.update_pose(0.016, 0.0, Vector3.ZERO, true, false, "", true, false)
	_check(avatar.weapon_mount.position.distance_to(Vector3.ZERO) > 0.001 and avatar._spin_root.rotation.x > 0.01, "%s weapon kicks back and the body rocks" % model_name)
	avatar.update_pose(0.2, 0.0, Vector3.ZERO, true, false, "", true, false)
	_check(not avatar._flash.visible, "%s muzzle flash is brief" % model_name)
	avatar.flinch(Vector3(1.0, 0, 0.5), 1.0)
	avatar.update_pose(0.016, 0.0, Vector3.ZERO, true, false, "", true, false)
	_check(avatar._spin_root.rotation.x > 0.15 and absf(avatar._spin_root.rotation.z) > 0.05, "%s flinches when hit" % model_name)
	for i in 40:
		avatar.update_pose(0.05, 0.0, Vector3.ZERO, true, false, "", true, false)
	_check(avatar._spin_root.rotation.length() < 0.02, "%s flinch settles" % model_name)
	for i in 8:
		avatar.update_pose(0.05, 8.5, Vector3(0, 0, -8.5), true, false, "", true, false)
	_check(avatar._upper_clip == "" and avatar._carry > 0.9 and avatar._spin_root.rotation.x < -0.05, "%s sprints with the weapon carried low and leaning forward" % model_name)
	avatar.update_pose(0.05, 3.0, Vector3(0, 0, -3.0), true, false, "", true, false)
	avatar.set_team_color(Color("#12AB34"))
	var mats: Array = avatar.skeleton.get_meta("team_materials")
	_check(not mats.is_empty() and (mats[0] as StandardMaterial3D).albedo_color.is_equal_approx(Color("#12AB34")), "%s team colour recolours the soldier parts" % model_name)
	_check(avatar.lower != null and avatar.lower.has_animation("Running_A") and avatar.lower.has_animation("Death_A"), "%s has the shared clips" % model_name)
	# The soldier body: one skinned mesh on the skeleton (no leftover fantasy meshes), face parts on the head, and
	# the skin really follows the animation.
	await process_frame
	var body := avatar.skeleton.get_node_or_null(SOLDIER.BODY_NAME) as MeshInstance3D
	_check(body != null and body.skin != null and body.mesh != null and body.mesh.get_surface_count() >= 2 and body.mesh.get_surface_count() <= 3, "%s soldier body is one skinned mesh with %d surfaces" % [model_name, body.mesh.get_surface_count() if body != null else 0])
	var stray := 0
	for child in avatar.skeleton.get_children():
		if child is MeshInstance3D and child != body and not String(child.name).begins_with(SOLDIER.BODY_NAME + "_LOD"):
			stray += 1
	_check(stray == 0, "%s keeps no leftover fantasy mesh (%d)" % [model_name, stray])
	var foot := avatar.skeleton.find_bone("foot.r")
	_check(foot >= 0, "%s has a right foot bone" % model_name)
	if foot >= 0:
		avatar.play_base("Running_A", 1.0, true)
		var reach := 0.0
		var samples: Array[Vector3] = []
		for t in [0.0, 0.15, 0.3, 0.45, 0.6, 0.75]:
			avatar.lower.seek(t, true)
			await process_frame
			samples.append(avatar.skeleton.get_bone_global_pose(foot).origin)
		for first_pos in samples:
			for second_pos in samples:
				reach = maxf(reach, first_pos.distance_to(second_pos))
		_check(reach > 0.15, "%s foot follows the run clip (%.2f m stride)" % [model_name, reach])
	_check(avatar.lower.get_animation("Idle").loop_mode == Animation.LOOP_LINEAR, "%s Idle loops" % model_name)
	var upper_clip := avatar.upper.get_animation("2H_Ranged_Aiming")
	var full_clip := avatar.lower.get_animation("2H_Ranged_Aiming")
	_check(upper_clip.get_track_count() > 4 and upper_clip.get_track_count() < full_clip.get_track_count(), "%s upper-body layer is a strict subset (%d of %d tracks)" % [model_name, upper_clip.get_track_count(), full_clip.get_track_count()])
	var head := avatar.skeleton.find_bone("head")
	var head_height := avatar.skeleton.get_bone_global_rest(head).origin.y * avatar._animation_scale
	_check(head_height > 1.25 and head_height < 1.75, "%s neck height %.2f m is a human size" % [model_name, head_height])
	_check(avatar.skeleton.find_bone("handslot.r") >= 0, "%s has a right hand slot" % model_name)
	for weapon_id in PLAYER.WEAPON_STATS:
		avatar.set_weapon(weapon_id, Color.WHITE)
		_check(is_instance_valid(avatar.weapon_mount) and avatar.weapon_mount.get_parent() is BoneAttachment3D, "%s holds %s in its hand" % [model_name, weapon_id])
	# Drive every state for a few frames; nothing may error and the clip must change as expected.
	avatar.update_pose(0.016, 6.0, Vector3(0, 0, -6.0), true, false, "", true, false)
	_check(avatar.lower.current_animation == "Running_A" and avatar._upper_clip == "2H_Ranged_Aiming", "%s runs with the upper-body aim layer" % model_name)
	avatar.update_pose(0.016, 0.0, Vector3.ZERO, true, false, "", true, true)
	_check(avatar._upper_clip == "2H_Ranged_Reload", "%s reload layer" % model_name)
	avatar.update_pose(0.016, 0.0, Vector3.ZERO, true, false, "", false, false)
	_check(avatar._upper_clip == "" and not avatar.weapon_mount.visible, "%s unarmed hides the weapon and drops the layer" % model_name)
	for id in CATALOG.IDS:
		avatar.update_pose(0.1, 0.0, Vector3.ZERO, true, false, id, false, false)
		_check(avatar.lower.current_animation == AVATAR.EMOTE_CLIPS[id].clip or AVATAR.EMOTE_CLIPS[id].has("alt"), "%s plays emote %s" % [model_name, id])
	avatar.update_pose(0.1, 0.0, Vector3.ZERO, true, false, "spin", false, false)
	avatar.update_pose(0.3, 0.0, Vector3.ZERO, true, false, "spin", false, false)
	_check(absf(avatar._spin_root.rotation.y) > 0.01, "%s spin emote turns the body" % model_name)
	avatar.update_pose(0.1, 0.0, Vector3.ZERO, true, false, "", false, false)
	# Upright again; only the small standing weight shift (IDLE_SWAY) may remain.
	_check(avatar._spin_root.rotation.length() <= AVATAR.IDLE_SWAY + 0.0001 and avatar._spin_root.position.is_zero_approx(), "%s pose resets after an emote" % model_name)
	avatar.set_dead(true)
	_check(avatar.lower.current_animation == "Death_A", "%s plays the death clip" % model_name)
	avatar.set_dead(false)
	_check(avatar.lower.current_animation == "Idle", "%s returns to Idle after respawn" % model_name)
	await process_frame
	avatar.queue_free()

## Distance detail: far and unseen bodies animate less often but end up in the same pose, and the BIG_HEAD event
## reaches the head other players actually see.
func _check_detail_levels() -> void:
	_check(AVATAR.animation_interval(10.0, false, false) == 0.0, "a near body animates every frame")
	_check(AVATAR.animation_interval(5.0, true, false) == 0.0, "a body right behind the camera still animates every frame")
	_check(AVATAR.animation_interval(50.0, false, false) > 0.0, "a distant body animates less often")
	_check(AVATAR.animation_interval(100.0, false, false) > AVATAR.animation_interval(50.0, false, false), "the farther, the less often")
	_check(AVATAR.animation_interval(20.0, true, false) > 0.0, "a body behind the camera animates less often")
	_check(AVATAR.animation_interval(25.0, false, false) == 0.0 and AVATAR.animation_interval(25.0, false, true) > 0.0, "phones step down sooner")
	var avatar := AVATAR.new()
	root.add_child(avatar)
	avatar.build("outfit_default", Color.RED)
	await process_frame
	avatar.set_animation_interval(0.2)
	_check(avatar.lower.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL, "reduced detail advances the clips by hand")
	avatar.play_base("Running_A", 1.0, true)
	var start: float = avatar.lower.current_animation_position
	avatar.update_pose(0.05, 6.0, Vector3(0, 0, -6), true, false, "", false, false)
	_check(is_equal_approx(avatar.lower.current_animation_position, start), "nothing moves before the interval has passed")
	for i in 4:
		avatar.update_pose(0.05, 6.0, Vector3(0, 0, -6), true, false, "", false, false)
	_check(avatar.lower.current_animation_position > start + 0.15, "after the interval the clip has caught up")
	avatar.set_animation_interval(0.0)
	_check(avatar.lower.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE, "full detail returns to normal processing")
	var head: int = avatar.skeleton.find_bone("head")
	var normal: Vector3 = avatar.skeleton.get_bone_pose_scale(head)
	avatar.set_big_head(true)
	for i in 3:
		await process_frame
	_check(avatar.skeleton.get_bone_pose_scale(head).is_equal_approx(normal * AVATAR.BIG_HEAD_SCALE), "BIG_HEAD enlarges the head, and the clips leave it enlarged")
	avatar.set_big_head(false)
	_check(avatar.skeleton.get_bone_pose_scale(head).is_equal_approx(normal), "the head returns to its size")
	avatar.queue_free()
	var remote := REMOTE.new()
	root.add_child(remote)
	await process_frame
	remote.set_big_head(true)
	remote.set_player_identity("Changer", Color.BLUE, "outfit_neon", null)
	var rebuilt: Node3D = remote.get("_avatar")
	_check(rebuilt.skeleton.get_bone_pose_scale(rebuilt.skeleton.find_bone("head")).x > 1.5, "a rebuilt avatar keeps the big head")
	remote.queue_free()

func _check_remote_player() -> void:
	var remote := Node3D.new()
	remote.set_script(REMOTE)
	root.add_child(remote)
	await process_frame
	remote.set_player_identity("Tester", Color("#27D7E7"), "outfit_iron_vanguard", null)
	var avatar: Node3D = remote.get("_avatar")
	_check(is_instance_valid(avatar), "remote players get a skeletal avatar")
	if is_instance_valid(avatar):
		_check(avatar.model_name == "vanguard", "remote player outfit picks its character, got %s" % avatar.model_name)
		var visual: MeshInstance3D = remote.get("_visual")
		_check(visual.mesh == null and visual.get_child_count() == 0, "no unseen procedural body is built beside the skeletal avatar")
		_check(remote.get("_motion_rig") == null and remote.get("_weapon_mount") == null, "no second rig or weapon is animated for a remote player")
		remote.sync_weapon("carbine", true)
		_check(is_instance_valid(avatar.weapon_mount), "remote avatar holds the synced weapon")
		remote.apply_network_state(Vector3(2, 0, 0), 0.0, false, 100.0, false, "", "wave", false)
		for i in 4:
			await process_frame
		_check(avatar.lower.current_animation == "Spellcast_Raise", "networked emote drives the skeletal clip, got %s" % avatar.lower.current_animation)
		remote.apply_network_state(Vector3(2, 0, 0), 0.0, false, 0.0, true, "", "", false)
		await process_frame
		_check(avatar.lower.current_animation == "Death_A", "networked death plays the death clip")
	remote.queue_free()
