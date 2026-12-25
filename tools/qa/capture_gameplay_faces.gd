extends SceneTree
## Faces in the real Citadel gameplay scene. The real main.gd runs the map and the world; six remote soldiers are
## created and driven through main.gd's own network handlers (_on_remote_player_state, _on_blaster_fx_received), as if
## a server were sending snapshots. Time is virtual (fixed 1/30 s steps, the remotes' own _process called by hand), so
## video frames are evenly spaced even though a software renderer is slow.
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a -s "-screen 0 1400x900x24" godot --path . --rendering-driver opengl3 \
##       --script tools/qa/capture_gameplay_faces.gd
## Writes: states/<state>_<look>.png (face close-ups per state and look), distance/dist_<metres>.png (the same group
## from 3 m to 90 m), video/frame_00000.png ... (the story, 30 fps; assemble with ffmpeg), and prints GAMEFACE lines.

class OfflineGame extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Face capture"
		player_profile = {"avatar_color_id": "color_cyan", "outfit_id": "outfit_default"}
		selected_map_index = 0
		pending_launch_action = "practice"

	func _start_multiplayer_client() -> void:
		network = NETWORK_SCRIPT.new()
		network.name = "OxenWarNet"
		add_child(network)

	func _send_presence_heartbeat() -> void:
		pass

const OUTFITS := ["outfit_default", "outfit_runner", "outfit_neon", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel"]
const LOOKS := ["operator", "scout", "neon", "ghost", "vanguard", "sentinel"]
const WEAPON := "assault_rifle"
const DT := 1.0 / 30.0
const ROW_Z := 6.0
const SPACING := 1.35
const ROW_X0 := -3.375

var output := ""
var game: Node3D
var camera: Camera3D
var ground_y: Array[float] = []
var face_sign := {}
var custom_positions: Array[Vector3] = []
var custom_yaw := PI
var remotes: Array = []
var time := 0.0
var video_frames := 0
var recording := false
var video_group := 0
var video_size := Vector2i(1024, 576)

# The server's view of the soldiers (the same for all six; every look reacts in its own way).
var s_pos_z := -6.0
var s_lift := 0.0
var s_grounded := true
var s_health := 100.0
var s_dead := false
var s_result := ""
var s_yaw := PI


func _initialize() -> void:
	call_deferred("_run")


func _row_x(index: int) -> float:
	return ROW_X0 + float(index) * SPACING


func _ground_at(x: float, z: float) -> float:
	var space := game.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 30.0, z), Vector3(x, -10.0, z))
	var hit := space.intersect_ray(query)
	return float(hit.position.y) if not hit.is_empty() else NAN


func _push_state() -> void:
	for index in OUTFITS.size():
		var position := Vector3(_row_x(index), ground_y[index] + s_lift, s_pos_z)
		if not custom_positions.is_empty():
			position = custom_positions[index]
		var state := {
			"display_name": "Soldier %s" % LOOKS[index], "color": "#27D7E7", "outfit_id": OUTFITS[index],
			"equipped_weapon_id": WEAPON, "grounded": s_grounded, "pitch": 0.0, "reload_left": 0.0,
			"position": position, "yaw": custom_yaw if not custom_positions.is_empty() else s_yaw, "sliding": false, "health": s_health, "dead": s_dead,
			"team_id": "red", "emote_id": "", "is_swimming": false, "match_outcome": s_result,
		}
		game._on_remote_player_state(100 + index, state)


## One virtual frame: the server state goes in through main.gd's handler, then every remote advances by DT.
func _tick(frames: int = 1) -> void:
	for step in frames:
		time += DT
		_push_state()
		for remote in remotes:
			remote._snapshots.clear()
			remote._process(DT)
			# Clips advance on the virtual clock too (see _run), so what is on screen is exactly this frame.
			remote._avatar.lower.advance(DT)
			if remote._avatar.upper != null:
				remote._avatar.upper.advance(DT)
		if recording:
			await _grab_video_frame()


func _grab_video_frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(output.path_join("video/g%d_%05d.png" % [video_group, video_frames]))
	video_frames += 1


func _aim(position: Vector3, target: Vector3, fov: float = 40.0) -> void:
	camera.fov = fov
	camera.position = position
	camera.look_at(target)


func _shot(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(path))


func _head(index: int) -> Vector3:
	return Vector3(_row_x(index), ground_y[index] + s_lift + 1.62, s_pos_z)


## Face close-ups of all six looks in the current state: the camera follows each soldier's own eyes and the way the
## face points (so a crouching, leaning or turned soldier is still framed), 1.1 m away, cropped around the eyes.
func _closeups(state_name: String) -> void:
	for index in remotes.size():
		var rig = remotes[index]._avatar.face
		remotes[index]._name_tag.visible = false
		var eyes := Vector3.ZERO
		# Two passes: the bone attachments follow the skeleton one frame late, so frame, wait a frame, frame again.
		for pass_index in 2:
			var eye_l: Node3D = rig.part("FaceEyeL")
			var eye_r: Node3D = rig.part("FaceEyeR")
			eyes = (eye_l.global_position + eye_r.global_position) * 0.5
			# The pupils sit in front of the eyeballs: that is the way the face points.
			var pupil_l: Node3D = rig.part("FacePupilL")
			# The eye's own z axis, signed once (at the first, calm close-up) by where the pupil sits.
			if not face_sign.has(index):
				face_sign[index] = 1.0 if eye_l.global_basis.z.dot(pupil_l.global_position - eye_l.global_position) >= 0.0 else -1.0
			var forward: Vector3 = eye_l.global_basis.z * float(face_sign[index])
			forward.y = 0.0
			forward = forward.normalized()
			_aim(eyes + forward * 1.1 + Vector3(0.0, 0.03, 0.0), eyes, 30.0)
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var center := image.get_size() / 2
		var crop := image.get_region(Rect2i(center - Vector2i(190, 190), Vector2i(380, 380)))
		crop.save_png(output.path_join("states/%s_%s.png" % [state_name, LOOKS[index]]))
		print("GAMEFACE state=%s look=%s expression=%s detail=%s eyes=%s cam=%s" % [state_name, LOOKS[index], rig.expression, str(rig.has_detail()), str(eyes), str(camera.position)])


func _run() -> void:
	output = OS.get_environment("OXENWAR_CAPTURE_DIR")
	for sub in ["states", "distance", "video"]:
		DirAccess.make_dir_recursive_absolute(output.path_join(sub))
	root.size = video_size
	game = OfflineGame.new()
	root.add_child(game)
	await create_timer(1.0).timeout
	var player: Node3D = game.get("player")
	player.set("_intro_left", 0.0)
	player.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for node in game.get_children():
		if node is CanvasLayer:
			(node as CanvasLayer).visible = false
	camera = Camera3D.new()
	game.add_child(camera)
	camera.far = 400.0
	camera.current = true
	for index in OUTFITS.size():
		ground_y.append(_ground_at(_row_x(index), ROW_Z) if not is_nan(_ground_at(_row_x(index), ROW_Z)) else 0.0)
	print("GAMEFACE ground %s" % str(ground_y))
	_push_state()
	remotes = []
	for index in OUTFITS.size():
		remotes.append(game.remote_players[100 + index])
		remotes[index].set_process(false)
		remotes[index]._avatar.lower.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if remotes[index]._avatar.upper != null:
			remotes[index]._avatar.upper.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	game.set("_round_finished", false)
	# Settle: a second of idling in the real scene.
	_aim(Vector3(0.0, 2.2, ROW_Z + 8.5), Vector3(0.0, 1.2, ROW_Z - 1.0), 45.0)
	s_pos_z = ROW_Z
	await _tick(45)

	if OS.get_environment("OXENWAR_ONLY_VIDEO") == "":
		await _stills()
	if OS.get_environment("OXENWAR_SKIP_VIDEO") == "":
		await _video()
	game.free()
	quit(0)


func _stills() -> void:
	# --- Stills per state (close-ups; the real scene lighting) ---
	for index in remotes.size():
		remotes[index]._avatar.face.rng.seed = 100 + index
	for index in remotes.size():
		remotes[index]._avatar.face._until_blink = 99.0
		remotes[index]._avatar.face._until_quirk = 99.0
		remotes[index]._avatar.face._until_gaze = 99.0
	await _tick(20)
	await _closeups("idle")
	# Running: the soldiers sprint toward the camera.
	s_pos_z = ROW_Z - 12.0
	await _tick(30)
	for frame in 20:
		s_pos_z += 7.0 * DT
		await _tick()
	await _closeups("run")
	s_pos_z = ROW_Z
	await _tick(45)
	# Jump (in the air for half a second).
	s_grounded = false
	s_lift = 0.9
	await _tick(15)
	await _closeups("jump")
	s_grounded = true
	s_lift = 0.0
	await _tick(4)
	await _closeups("land")
	await _tick(30)
	# A long fall.
	s_grounded = false
	s_lift = 3.0
	await _tick(33)
	await _closeups("fall")
	s_grounded = true
	s_lift = 0.0
	await _tick(30)
	# A hit.
	s_health = 55.0
	await _tick(4)
	await _closeups("hurt")
	await _tick(30)
	# A shot.
	for remote in remotes:
		remote.play_weapon_fire(WEAPON)
	await _tick(4)
	await _closeups("focus")
	await _tick(30)
	# Knocked out and back (surprise on respawn).
	s_health = 0.0
	s_dead = true
	await _tick(3)
	s_health = 100.0
	s_dead = false
	await _tick(6)
	await _closeups("surprise")
	await _tick(40)
	# Round result.
	game.set("_round_finished", true)
	s_result = "win"
	await _tick(12)
	await _closeups("cheer")
	s_result = "loss"
	await _tick(24)
	await _closeups("sad")
	s_result = ""
	game.set("_round_finished", false)
	await _tick(30)

	# --- The same group from 3 m to 85 m (the camera is what the face LOD looks at), at a gameplay field of view.
	# As far as the Citadel has an open line of sight it is the real map; beyond that, on a flat floor high above the
	# map in the same world (same sun and sky), because the city has no 85 m straight street. ---
	var corridor := _find_corridor(60.0)
	var origin: Vector3 = corridor[0]
	var dir: Vector3 = corridor[1]
	var open_metres: float = corridor[2]
	print("GAMEFACE corridor origin=%s dir=%s open=%.0f m" % [str(origin), str(dir), open_metres])
	var floor_mesh := MeshInstance3D.new()
	var floor_box := BoxMesh.new()
	floor_box.size = Vector3(300.0, 1.0, 300.0)
	floor_mesh.mesh = floor_box
	floor_mesh.position = Vector3(0.0, 299.5, 0.0)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#7C6F57")
	floor_material.roughness = 0.95
	floor_mesh.material_override = floor_material
	game.add_child(floor_mesh)
	for index in remotes.size():
		remotes[index]._avatar.face._until_blink = 2.0
	for distance in [3.0, 6.0, 12.0, 25.0, 45.0, 70.0, 85.0]:
		var d: float = distance
		var real_map := d <= open_metres - 4.0
		var cam_origin := origin if real_map else Vector3(0.0, 301.7, 100.0)
		var cam_dir := dir if real_map else Vector3(0.0, 0.0, -1.0)
		var perp := Vector3(-cam_dir.z, 0.0, cam_dir.x)
		custom_yaw = atan2(cam_dir.x, cam_dir.z)
		custom_positions.clear()
		for index in remotes.size():
			var flat := cam_origin + cam_dir * d + perp * (float(index) - 2.5) * SPACING
			flat.y = _ground_at(flat.x, flat.z) if real_map else 300.0
			custom_positions.append(flat)
			remotes[index].global_position = flat
			remotes[index]._previous_position = flat
			remotes[index]._has_previous_position = true
		_aim(cam_origin, cam_origin + cam_dir * d + Vector3(0.0, 1.0, 0.0), 70.0)
		await _tick(40)
		await _shot("distance/dist_%02d.png" % int(d))
		var hits := 0
		var visible_parts := 0
		for remote in remotes:
			var rig = remote._avatar.face
			hits += 1 if rig.has_detail() else 0
			for part_name in rig._parts:
				if (rig._parts[part_name] as Node3D).is_visible_in_tree():
					visible_parts += 1
		print("GAMEFACE distance=%.0f m scene=%s faces_with_detail=%d/6 visible_face_parts=%d" % [d, "citadel" if real_map else "floor", hits, visible_parts])
	custom_positions.clear()
	floor_mesh.queue_free()


## A camera spot, a direction and the metres of clear sight there (nothing solid at foot, chest or head height for
## the width of the row, walkable level ground all the way), searched inside the playable area.
func _find_corridor(length: float) -> Array:
	var space := game.get_world_3d().direct_space_state
	var best_clear := 0.0
	var best: Array = [Vector3(0.0, 1.7, 6.0), Vector3(0.0, 0.0, -1.0)]
	for gx in range(-50, 51, 5):
		for gz in range(-50, 51, 5):
			var floor_y := _ground_at(float(gx), float(gz))
			if is_nan(floor_y) or floor_y > 2.0 or floor_y < -1.0:
				continue
			var origin := Vector3(float(gx), floor_y + 1.7, float(gz))
			for step in 16:
				var angle := float(step) * TAU / 16.0
				var dir := Vector3(sin(angle), 0.0, cos(angle))
				var clear := length
				var side := Vector3(-dir.z, 0.0, dir.x)
				for lateral in [-4.0, 0.0, 4.0]:
					for height in [0.25, 1.0, 1.9]:
						var from := Vector3(origin.x, floor_y + float(height), origin.z)
						var query := PhysicsRayQueryParameters3D.create(from, from + dir * length + side * float(lateral))
						var hit := space.intersect_ray(query)
						if not hit.is_empty():
							clear = minf(clear, from.distance_to(hit.position))
				for meters in range(5, int(length) + 1, 5):
					var at := origin + dir * float(meters)
					var ground := _ground_at(at.x, at.z)
					if is_nan(ground) or absf(ground - floor_y) > 0.6:
						clear = minf(clear, float(meters) - 5.0)
						break
				if clear > best_clear:
					best_clear = clear
					best = [origin, dir]
	return [best[0], best[1], best_clear]


func _video() -> void:
	# Two takes of three soldiers each (close enough to read the faces), the whole story in one go, 30 fps.
	for group in [0, 3]:
		s_pos_z = ROW_Z - 12.0
		s_yaw = PI
		s_lift = 0.0
		s_grounded = true
		s_health = 100.0
		s_dead = false
		s_result = ""
		game.set("_round_finished", false)
		video_frames = 0
		recording = false
		video_group = group
		for index in remotes.size():
			var rig = remotes[index]._avatar.face
			rig.freeze_idle = false
			rig.rng.seed = 7 + index
			rig._until_blink = 1.0 + 0.3 * float(index)
			rig._until_gaze = 0.8
			rig._until_quirk = 2.0 + 0.8 * float(index % 3)
			remotes[index]._name_tag.visible = false
		var center_x := _row_x(group + 1)
		_aim(Vector3(center_x, 1.75, ROW_Z + 5.4), Vector3(center_x, 1.35, ROW_Z - 0.5), 42.0)
		await _tick(45)
		recording = true
		for frame in 51:
			s_pos_z += 7.0 * DT
			await _tick()
		s_pos_z = ROW_Z
		await _tick(15)
		s_grounded = false
		s_lift = 0.9
		await _tick(15)
		s_grounded = true
		s_lift = 0.0
		await _tick(30)
		s_grounded = false
		s_lift = 1.6
		await _tick(30)
		s_grounded = true
		s_lift = 0.0
		await _tick(30)
		s_health = 55.0
		await _tick(30)
		for remote in remotes:
			remote.play_weapon_fire(WEAPON)
		await _tick(20)
		for remote in remotes:
			remote.play_weapon_fire(WEAPON)
		await _tick(30)
		s_health = 0.0
		s_dead = true
		await _tick(45)
		s_health = 100.0
		s_dead = false
		await _tick(45)
		game.set("_round_finished", true)
		s_result = "win"
		await _tick(36)
		s_result = "loss"
		await _tick(36)
		recording = false
		print("GAMEFACE video group=%d frames=%d" % [group, video_frames])
