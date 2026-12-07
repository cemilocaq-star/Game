extends SceneTree
## What the face system costs. Measurements on THIS machine (a cloud CPU with a software renderer), so the numbers are
## comparisons between settings, not phone frame times. Run with a display (xvfb) and `--rendering-driver opengl3`:
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/measure_faces.gd
## Part 1 (CPU): microseconds per frame spent in the face rig for N soldiers, per setting
##   (every frame always / settled-skip / LOD by distance / low-quality LOD / far hidden), plus the whole avatar update for scale.
## Part 2 (renderer): objects and draw calls with N soldiers when the faces are drawn and when they are hidden.
## Writes measure_faces.json into OXENWAR_CAPTURE_DIR and prints FACEPERF lines.

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const FACE := preload("res://scripts/face_expression.gd")
const OUTFITS := ["outfit_default", "outfit_runner", "outfit_neon", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel"]
const SOLDIERS := 10
const FRAMES := 900
const DT := 1.0 / 60.0

var avatars: Array = []
var results := {}


func _initialize() -> void:
	call_deferred("_run")


func _build(count: int) -> void:
	for avatar in avatars:
		avatar.queue_free()
	avatars.clear()
	for index in count:
		var avatar := AVATAR.new()
		root.add_child(avatar)
		avatar.build(OUTFITS[index % OUTFITS.size()], Color("#4C91FF"))
		avatar.position = Vector3(float(index % 5) * 1.5, 0.0, float(index / 5) * 1.5)
		avatars.append(avatar)


## A soldier's day: standing, running, a jump, a hit, a shot - so the rig is not measured in its settled state only.
func _drive(avatar, frame: int) -> void:
	var t := float(frame) * DT
	var cycle := fmod(t + float(avatars.find(avatar)) * 0.7, 8.0)
	var speed := 0.0
	var grounded := true
	if cycle > 2.0 and cycle < 5.0:
		speed = 7.0
	if cycle > 5.5 and cycle < 6.0:
		grounded = false
	if absf(cycle - 6.5) < DT:
		avatar.flinch(Vector3.ZERO, 1.0)
	if absf(cycle - 7.2) < DT:
		avatar.fire()
	avatar.update_pose(DT, speed, Vector3(0, 0, speed), grounded, false, "", false, false)


## Microseconds per frame spent in face.update for all soldiers, with `setup` run once per soldier first.
func _face_cost(setup: Callable, standing_still: bool) -> Dictionary:
	for avatar in avatars:
		avatar.face.apply_count = 0
		avatar.face.update_count = 0
		setup.call(avatar)
	var face_usec := 0
	var whole_usec := 0
	for frame in FRAMES:
		for avatar in avatars:
			var begin := Time.get_ticks_usec()
			if standing_still:
				avatar.update_pose(DT, 0.0, Vector3.ZERO, true, false, "", false, false)
			else:
				_drive(avatar, frame)
			whole_usec += Time.get_ticks_usec() - begin
	# Second pass: only the face update, same inputs, to isolate it from the skeleton and clip work.
	for avatar in avatars:
		avatar.face.apply_count = 0
		avatar.face.update_count = 0
	for frame in FRAMES:
		for avatar in avatars:
			var expression: String = "run" if (not standing_still and fmod(float(frame) * DT, 8.0) > 2.0 and fmod(float(frame) * DT, 8.0) < 5.0) else "neutral"
			var begin := Time.get_ticks_usec()
			avatar.face.update(DT, expression)
			face_usec += Time.get_ticks_usec() - begin
	var applies := 0
	var updates := 0
	for avatar in avatars:
		applies += avatar.face.apply_count
		updates += avatar.face.update_count
	return {
		"face_us_per_frame_all": float(face_usec) / float(FRAMES),
		"face_us_per_soldier_frame": float(face_usec) / float(FRAMES * avatars.size()),
		"avatar_update_us_per_frame_all": float(whole_usec) / float(FRAMES),
		"applies_per_soldier_per_s": float(applies) / float(avatars.size()) / (float(FRAMES) * DT),
		"updates_per_soldier_per_s": float(updates) / float(avatars.size()) / (float(FRAMES) * DT),
	}


func _record(name: String, data: Dictionary) -> void:
	results[name] = data
	print("FACEPERF %s %s" % [name, JSON.stringify(data)])


func _run() -> void:
	root.size = Vector2i(960, 540)
	_build(SOLDIERS)
	# Warm up (first frames build caches and meshes).
	for frame in 120:
		for avatar in avatars:
			_drive(avatar, frame)
	var all_near := func(avatar) -> void:
		avatar.face.always_apply = true
		avatar.face.set_lod(true, 0.0)
	_record("A_every_frame_apply_running_mix", _face_cost(all_near, false))
	_record("A_every_frame_apply_standing", _face_cost(all_near, true))
	var settled := func(avatar) -> void:
		avatar.face.always_apply = false
		avatar.face.set_lod(true, 0.0)
	_record("B_settled_skip_running_mix", _face_cost(settled, false))
	_record("B_settled_skip_standing", _face_cost(settled, true))
	var mid := func(avatar) -> void:
		avatar.set_face_distance(30.0, false)
		avatar.face.always_apply = false
	_record("C_lod_30m", _face_cost(mid, false))
	var far := func(avatar) -> void:
		avatar.set_face_distance(60.0, false)
		avatar.face.always_apply = false
	_record("D_lod_60m", _face_cost(far, false))
	var low := func(avatar) -> void:
		avatar.set_face_distance(30.0, true)
		avatar.face.always_apply = false
	_record("E_lod_30m_low_quality", _face_cost(low, false))
	var gone := func(avatar) -> void:
		avatar.set_face_distance(90.0, false)
	_record("F_beyond_70m_hidden", _face_cost(gone, false))
	# Mesh counts per soldier.
	var parts := 0
	var visible_parts := 0
	for avatar in avatars:
		avatar.set_face_distance(5.0, false)
		avatar.face.always_apply = false
	for avatar in avatars:
		for name in avatar.face._parts:
			var node: Node3D = avatar.face._parts[name]
			parts += 1
			if node.is_visible_in_tree():
				visible_parts += 1
	results["face_parts_per_soldier"] = float(parts) / float(avatars.size())
	results["face_parts_visible_per_soldier"] = float(visible_parts) / float(avatars.size())
	print("FACEPERF parts per soldier %.1f, visible %.1f" % [results["face_parts_per_soldier"], results["face_parts_visible_per_soldier"]])

	# Part 2: renderer. A camera that sees all soldiers; objects/draw calls with faces drawn and with faces hidden.
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -25, 0)
	world.add_child(sun)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(3.0, 2.0, 9.0)
	camera.look_at(Vector3(3.0, 1.0, 0.0))
	camera.current = true
	for avatar in avatars:
		avatar.set_face_distance(5.0, false)
		avatar.face.set_lod(true, 0.0)
	for frame in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var shown := _render_info()
	for avatar in avatars:
		avatar.face.set_lod(false, 0.0)
	for frame in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var hidden := _render_info()
	results["render_faces_drawn"] = shown
	results["render_faces_hidden"] = hidden
	print("FACEPERF render drawn %s" % JSON.stringify(shown))
	print("FACEPERF render hidden %s" % JSON.stringify(hidden))
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	if out != "":
		var file := FileAccess.open(out.path_join("measure_faces.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(results, "  "))
		file.close()
	quit(0)


func _render_info() -> Dictionary:
	return {
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
	}
