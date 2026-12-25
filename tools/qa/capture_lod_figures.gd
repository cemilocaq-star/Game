extends SceneTree
## IP-7: the soldier body's three LOD meshes side by side (forced, same camera) and their silhouette overlap with level 0.
## One row per look: LOD0 | LOD1 | LOD2, in both team colours. Prints  LODFIG <look> lodN triangles=.. iou_vs_lod0=..
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_lod_figures.gd

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const BG := Color(1.0, 0.0, 1.0)

var camera: Camera3D


func _initialize() -> void:
	call_deferred("_run")


func _grab() -> Image:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _mask(img: Image) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(img.get_width() * img.get_height())
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var c := img.get_pixel(x, y)
			out[y * img.get_width() + x] = 0 if (absf(c.r - 1.0) < 0.02 and c.g < 0.02 and absf(c.b - 1.0) < 0.02) else 1
	return out


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	if out.is_empty():
		push_error("set OXENWAR_CAPTURE_DIR")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(360, 640)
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
	root.add_child(sun)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.position = Vector3(0.0, 0.95, 3.4)
	camera.fov = 40.0
	var strips := {}
	for look in AVATAR.MODELS:
		var outfit := "outfit_default"
		for key in AVATAR.SOLDIER.OUTFIT_LOOKS:
			if AVATAR.SOLDIER.OUTFIT_LOOKS[key] == look:
				outfit = key
		var avatar := AVATAR.new()
		root.add_child(avatar)
		avatar.build(outfit, Color("#4C91FF"))
		avatar.set_process(false)
		avatar.get_node("TeamRing").visible = false
		avatar.lower.play("Idle", 0.0)
		avatar.lower.seek(0.5, true)
		avatar.lower.pause()
		var images: Array[Image] = []
		var masks: Array = []
		for level in range(AVATAR.SOLDIER.LOD_LEVELS):
			for child in avatar.skeleton.get_children():
				if child is MeshInstance3D and String(child.name).begins_with(AVATAR.SOLDIER.BODY_NAME):
					var is_level := String(child.name) == (AVATAR.SOLDIER.BODY_NAME if level == 0 else "%s_LOD%d" % [AVATAR.SOLDIER.BODY_NAME, level])
					(child as MeshInstance3D).visible = is_level
					(child as MeshInstance3D).visibility_range_begin = 0.0
					(child as MeshInstance3D).visibility_range_end = 0.0
			# the face parts follow the face LOD, not the body's: hide them so the rows compare bodies
			for child in avatar.skeleton.find_children("Face*", "MeshInstance3D", true, false):
				(child as MeshInstance3D).visible = false
			var img := await _grab()
			img.convert(Image.FORMAT_RGBA8)
			images.append(img)
			masks.append(_mask(img))
			var tris := 0
			for child in avatar.skeleton.get_children():
				if child is MeshInstance3D and (child as MeshInstance3D).visible and String(child.name).begins_with(AVATAR.SOLDIER.BODY_NAME):
					for surface in range((child as MeshInstance3D).mesh.get_surface_count()):
						tris += ((child as MeshInstance3D).mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			var inter := 0
			var union := 0
			var base: PackedByteArray = masks[0]
			var now: PackedByteArray = masks[level]
			for i in range(base.size()):
				if base[i] == 1 or now[i] == 1:
					union += 1
					if base[i] == 1 and now[i] == 1:
						inter += 1
			print("LODFIG %s lod%d triangles=%d iou_vs_lod0=%.4f" % [look, level, tris, float(inter) / maxf(1.0, float(union))])
		strips[look] = images
		avatar.queue_free()
		await process_frame
	var width := 360
	var height := 640
	var sheet := Image.create(width * 3, height * strips.size(), false, Image.FORMAT_RGBA8)
	var row := 0
	for look in strips:
		for level in range(3):
			sheet.blit_rect((strips[look][level] as Image).get_region(Rect2i(0, 0, width, height)), Rect2i(0, 0, width, height), Vector2i(level * width, row * height))
		row += 1
	sheet.save_png(out.path_join("lod_figures.png"))
	quit()
