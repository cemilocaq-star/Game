extends SceneTree
## Every soldier look in every face expression under the same light, for a visual check, plus a pixel check that
## each expression really looks different (from the neutral face and from every other expression) and that the
## looks differ from each other. Needs a display (xvfb + software GL). Set OXENWAR_CAPTURE_DIR.
## xvfb-run -a -s "-screen 0 2000x2300x24" godot --path . --rendering-driver opengl3 --script tools/qa/capture_faces.gd
## Writes faces_sheet.png (columns: looks, rows: expressions) and faces_<look>.png strips; prints FACECHECK lines;
## exits 1 when two expressions of a look are too similar.

const AVATAR := preload("res://scripts/skeletal_avatar.gd")
const FACE := preload("res://scripts/face_expression.gd")
const OUTFITS := ["outfit_default", "outfit_runner", "outfit_neon", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel"]
const CELL := Vector2i(330, 270)
const CROP := 150
## Minimum mean colour difference (0..1 per channel) between two expressions of one look in the face crop.
const MIN_DIFF := 0.02
## The same expression on two different looks must differ at least this much (looks share a neutral base).
const MIN_LOOK_DIFF := 0.01

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	var rows: int = FACE.ALL.size()
	root.size = Vector2i(CELL.x * OUTFITS.size(), CELL.y * rows)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8FA3BC")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#BFC8D8")
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-25, 20, 0)
	world.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = float(rows) * 0.45
	camera.position = Vector3(float(OUTFITS.size() - 1) * 0.275, 1.55 - float(rows - 1) * 0.225, 6.0)
	world.add_child(camera)
	var heads := {}
	for column in range(OUTFITS.size()):
		for row in range(rows):
			var avatar := AVATAR.new()
			world.add_child(avatar)
			avatar.build(OUTFITS[column], Color("#4C91FF"))
			avatar.position = Vector3(float(column) * 0.55, -float(row) * 0.45, float(row) * 0.5)
			avatar.rotation.y = PI
			avatar.face.freeze_idle = true
			for frame in range(120):
				avatar.face.update(1.0 / 60.0, FACE.ALL[row])
			heads[Vector2i(column, row)] = avatar.position + Vector3(0.0, 1.595, 0.0)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var sheet := root.get_texture().get_image()
	sheet.save_png(out.path_join("faces_sheet.png"))
	print("CAPTURE faces_sheet")
	var crops := {}
	for key in heads:
		# Orthographic camera: world position -> pixel is a plain scale (pixels per metre = image height / camera size).
		var pixels_per_metre := float(sheet.get_height()) / camera.size
		var offset: Vector3 = heads[key] - camera.position
		var screen := Vector2(float(sheet.get_width()) * 0.5 + offset.x * pixels_per_metre, float(sheet.get_height()) * 0.5 - offset.y * pixels_per_metre)
		var rect := Rect2i(int(screen.x) - CROP / 2, int(screen.y) - CROP / 2, CROP, CROP)
		crops[key] = sheet.get_region(rect)
	# Same-look pairs: every expression against every other.
	for column in range(OUTFITS.size()):
		var worst := 99.0
		var worst_pair := ""
		for a in range(rows):
			for b in range(a + 1, rows):
				var difference := _difference(crops[Vector2i(column, a)], crops[Vector2i(column, b)])
				if difference < worst:
					worst = difference
					worst_pair = "%s/%s" % [FACE.ALL[a], FACE.ALL[b]]
		print("FACECHECK %s least different expressions %s diff=%.4f" % [OUTFITS[column], worst_pair, worst])
		if worst < MIN_DIFF:
			_failed = true
			push_error("expressions too similar for %s: %s (%.4f)" % [OUTFITS[column], worst_pair, worst])
	# The looks differ from each other in the same expression.
	for row in range(rows):
		var worst_look := 99.0
		for a in range(OUTFITS.size()):
			for b in range(a + 1, OUTFITS.size()):
				worst_look = minf(worst_look, _difference(crops[Vector2i(a, row)], crops[Vector2i(b, row)]))
		print("FACECHECK expression %s least different looks diff=%.4f" % [FACE.ALL[row], worst_look])
		if worst_look < MIN_LOOK_DIFF:
			_failed = true
	# One strip per look: all expressions side by side, enlarged.
	for column in range(OUTFITS.size()):
		var strip := Image.create(CROP * rows, CROP, false, Image.FORMAT_RGBA8)
		for row in range(rows):
			strip.blit_rect(crops[Vector2i(column, row)], Rect2i(0, 0, CROP, CROP), Vector2i(CROP * row, 0))
		strip.save_png(out.path_join("faces_%s.png" % OUTFITS[column].trim_prefix("outfit_")))
	quit(1 if _failed else 0)


## Mean absolute colour difference between two equally sized images (0..1).
func _difference(a: Image, b: Image) -> float:
	var total := 0.0
	var count := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			total += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			count += 3
	return total / float(maxi(count, 1))
