extends SceneTree
## Character art-direction measurements (IP-1): renders the six soldier looks with the real SkeletalAvatar.
##  * orthographic front / side / top silhouettes in Idle, Running_A, 2H_Ranged_Aiming and Death_A -> body extents in metres
##    (compared with the 0.38 m x 1.8 m player capsule that is the hitbox),
##  * perspective shots at 10 / 25 / 50 / 80 m in both team colours -> team colour pixel share and a hue classifier,
##  * triangles / surfaces / team-surface share per look.
## Needs a display (xvfb) - software GL is fine because everything is measured relative to the capsule or to the
## background, never in milliseconds.
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/measure_characters.gd

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const BG := Color(1.0, 0.0, 1.0)
const RED := Color("#F05A66")
const BLUE := Color("#4C91FF")
const CLIPS := {"idle": ["Idle", 0.5], "walk": ["Walking_A", 0.4], "run": ["Running_A", 0.3], "aim": ["2H_Ranged_Aiming", 0.4], "death": ["Death_A", 1.6]}
const DISTANCES := [10.0, 25.0, 50.0, 80.0]

var out := ""
var rig: Node3D
var camera: Camera3D
var report := {"looks": {}, "distance": {}}


func _initialize() -> void:
	call_deferred("_run")


func _grab() -> Image:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _is_bg(c: Color) -> bool:
	return absf(c.r - 1.0) < 0.02 and c.g < 0.02 and absf(c.b - 1.0) < 0.02


func _bbox(img: Image) -> Rect2i:
	var x0 := img.get_width()
	var y0 := img.get_height()
	var x1 := -1
	var y1 := -1
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if not _is_bg(img.get_pixel(x, y)):
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1) if x1 >= 0 else Rect2i()


func _triangles(skeleton: Node) -> Dictionary:
	var total := 0
	var surfaces := 0
	var body := 0
	var hidden := 0
	for node in skeleton.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		# The body's LOD chain holds three meshes of which one is drawn at a time: count the full-detail (near) one only.
		if String(node.name).begins_with(AVATAR.SOLDIER.BODY_NAME + "_LOD"):
			continue
		var visible_now := (node as MeshInstance3D).is_visible_in_tree()
		for s in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(s)
			var idx = arrays[Mesh.ARRAY_INDEX]
			var tris: int = (idx.size() if idx != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
			if not visible_now:
				hidden += tris
				continue
			total += tris
			surfaces += 1
			if node.name == AVATAR.SOLDIER.BODY_NAME:
				body += tris
	return {"triangles": total, "surfaces": surfaces, "body_triangles": body, "hidden_triangles": hidden}


func _make(look: String, team: Color) -> Node3D:
	var avatar := AVATAR.new()
	root.add_child(avatar)
	var outfit := "outfit_default"
	for key in AVATAR.SOLDIER.OUTFIT_LOOKS:
		if AVATAR.SOLDIER.OUTFIT_LOOKS[key] == look:
			outfit = key
	avatar.build(outfit, team)
	return avatar


func _pose(avatar: Node3D, clip: String, at: float) -> void:
	avatar.lower.play(clip, 0.0)
	avatar.lower.seek(at, true)
	avatar.lower.pause()


func _hue_family(c: Color) -> String:
	if c.s < 0.35 or c.v < 0.25:
		return ""
	var h := c.h * 360.0
	if h < 25.0 or h > 330.0:
		return "red"
	if h > 190.0 and h < 260.0:
		return "blue"
	return ""


func _run() -> void:
	out = OS.get_environment("OXENWAR_CAPTURE_DIR")
	if out.is_empty():
		push_error("set OXENWAR_CAPTURE_DIR")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(640, 640)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.light_energy = 1.1
	root.add_child(sun)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.current = true

	# ---- 1. orthographic silhouettes -> metres
	for look in AVATAR.MODELS:
		var avatar := _make(look, BLUE)
		avatar.set_process(false)
		avatar.get_node("TeamRing").visible = false # the ring is a ground marker, not body: widths below are the body only
		var tri := _triangles(avatar.skeleton)
		var entry := {"triangles": tri.triangles, "body_triangles": tri.body_triangles, "hidden_triangles": tri.hidden_triangles, "surfaces": tri.surfaces, "poses": {}}
		for key in CLIPS:
			_pose(avatar, CLIPS[key][0], CLIPS[key][1])
			await process_frame
			var extents := {}
			var views := {"front": [Vector3(0, 0.95, 5.0), Vector3(0, 0, 0)], "side": [Vector3(5.0, 0.95, 0), Vector3(0, 0, 0)], "top": [Vector3(0, 5.0, 0.001), Vector3(0, 0, 0)]}
			for view in views:
				camera.projection = Camera3D.PROJECTION_ORTHOGONAL
				camera.size = 2.4
				camera.global_position = views[view][0]
				camera.look_at(Vector3(0, 0.95, 0) if view != "top" else Vector3.ZERO, Vector3.UP if view != "top" else Vector3.FORWARD)
				var img := await _grab()
				var box := _bbox(img)
				var m := 2.4 / 640.0
				extents[view] = {"w_m": snappedf(box.size.x * m, 0.001), "h_m": snappedf(box.size.y * m, 0.001), "x0_m": snappedf((box.position.x - 320) * m, 0.001), "x1_m": snappedf((box.position.x + box.size.x - 320) * m, 0.001)}
				if key == "idle" and (view == "front" or view == "side"):
					img.save_png(out.path_join("sil_%s_%s.png" % [look, view]))
			entry.poses[key] = extents
		report.looks[look] = entry
		avatar.queue_free()
		await process_frame

	# ---- 2. team readability with distance
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 75.0
	for look in AVATAR.MODELS:
		for team_name in ["red", "blue"]:
			var colour := RED if team_name == "red" else BLUE
			var avatar := _make(look, colour)
			avatar.set_process(false)
			_pose(avatar, "Idle", 0.5)
			for distance in DISTANCES:
				camera.global_position = Vector3(0.0, 1.5, distance)
				camera.look_at(Vector3(0.0, 0.9, 0.0))
				var img := await _grab()
				var figure := 0
				var team_px := 0
				var wrong_px := 0
				var other := "blue" if team_name == "red" else "red"
				for y in range(img.get_height()):
					for x in range(img.get_width()):
						var c := img.get_pixel(x, y)
						if _is_bg(c):
							continue
						figure += 1
						var family := _hue_family(c)
						if family == team_name:
							team_px += 1
						elif family == other:
							wrong_px += 1
				var key := "%s_%s_%d" % [look, team_name, int(distance)]
				report.distance[key] = {"figure_px": figure, "team_px": team_px, "wrong_px": wrong_px, "classified": ("red" if team_px > wrong_px and team_name == "red" else ("blue" if team_px > wrong_px and team_name == "blue" else "wrong"))}
				if look == "operator" or distance == 50.0:
					img.save_png(out.path_join("dist_%s.png" % key))
			avatar.queue_free()
			await process_frame

	var f := FileAccess.open(out.path_join("character_metrics.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("MEASURE done")
	quit(0)
