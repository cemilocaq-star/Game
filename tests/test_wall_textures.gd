extends SceneTree
## IP-5: brick / stone / cobble textures. Seamless tiling, mortar share, bond, per-unit variation, normal map sanity,
## phone profile without normal maps, and the batcher still merging the normal-mapped pieces (draw calls) with tangents.

const WALL := preload("res://scripts/maps/wall_textures.gd")
const STYLE := preload("res://scripts/maps/citadel_style.gd")
const BATCH := preload("res://scripts/static_world_batcher.gd")

var failures: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _initialize() -> void:
	call_deferred("_run")


func _luma(c: Color) -> float:
	return c.get_luminance()


## Fraction of texels that are joint (height exactly 0).
func _joint_share(height: PackedFloat32Array) -> float:
	var joints := 0
	for h in height:
		if h <= 0.0:
			joints += 1
	return float(joints) / float(height.size())


func _run() -> void:
	for kind in ["brick", "stone", "cobble"]:
		var a: Dictionary = WALL.generate(kind)
		var again: Dictionary = WALL.generate(kind)
		var image: Image = a.albedo
		var height: PackedFloat32Array = a.height
		_check(image.get_width() == 128 and image.get_height() == 128, kind + ": 128 px tile")
		_check(image.get_data() == (again.albedo as Image).get_data(), kind + ": deterministic")
		# seamless: the step across the tile edge is no larger than typical neighbour steps inside the tile
		var inner := 0.0
		var edge := 0.0
		for i in range(128):
			for j in range(127):
				inner += absf(_luma(image.get_pixel(j, i)) - _luma(image.get_pixel(j + 1, i)))
				inner += absf(_luma(image.get_pixel(i, j)) - _luma(image.get_pixel(i, j + 1)))
			edge += absf(_luma(image.get_pixel(127, i)) - _luma(image.get_pixel(0, i)))
			edge += absf(_luma(image.get_pixel(i, 127)) - _luma(image.get_pixel(i, 0)))
		_check(edge / 256.0 <= inner / (256.0 * 127.0) * 3.0 + 0.01, "%s: tile edge is seamless (edge %.4f vs inner %.4f)" % [kind, edge / 256.0, inner / (256.0 * 127.0)])
		var share := _joint_share(height)
		_check(share > 0.08 and share < 0.30, "%s: mortar/joint share %.2f in 8-30%%" % [kind, share])
		# per-unit variation: the luminance spread across the whole tile is real but not noisy
		var values := PackedFloat32Array()
		for y in range(0, 128, 4):
			for x in range(0, 128, 4):
				values.append(_luma(image.get_pixel(x, y)))
		var mean := 0.0
		for v in values:
			mean += v
		mean /= values.size()
		var variance := 0.0
		for v in values:
			variance += (v - mean) * (v - mean)
		var spread := sqrt(variance / values.size())
		_check(spread > 0.03 and spread < 0.20, "%s: tonal spread %.3f" % [kind, spread])
		_check(mean > 0.6 and mean < 0.95, "%s: mean brightness %.2f keeps the palette colour readable" % [kind, mean])
		# the albedo is neutral enough for the palette colour to stay the dominant hue
		var tint := 0.0
		for y in range(0, 128, 8):
			for x in range(0, 128, 8):
				var c := image.get_pixel(x, y)
				tint = maxf(tint, maxf(absf(c.r - c.g), absf(c.b - c.g)))
		_check(tint < 0.12, "%s: hue shift %.3f stays small" % [kind, tint])
		# normal map: unit vectors, mostly facing out, seamless size
		var normal: Image = WALL.normal_from_height(height, 3.0)
		var worst := 0.0
		var flat := 0
		for y in range(0, 128, 3):
			for x in range(0, 128, 3):
				var c := normal.get_pixel(x, y)
				var n := Vector3(c.r * 2.0 - 1.0, c.g * 2.0 - 1.0, c.b * 2.0 - 1.0)
				worst = maxf(worst, absf(n.length() - 1.0))
				if n.z > 0.97:
					flat += 1
		_check(worst < 0.02, "%s: normal vectors are unit length (error %.3f)" % [kind, worst])
		_check(flat > 600, "%s: faces are mostly flat in the normal map (%d samples)" % [kind, flat])
	# bond: brick courses are shifted by half a brick, so the joint columns differ between neighbouring courses
	var brick: Dictionary = WALL.generate("brick")
	var heights: PackedFloat32Array = brick.height
	var joint_columns_a := []
	var joint_columns_b := []
	for x in range(128):
		if heights[8 * 128 + x] <= 0.0 and heights[8 * 128 + (x + 127) % 128] > 0.0:
			joint_columns_a.append(x)
		if heights[(16 + 8) * 128 + x] <= 0.0 and heights[(16 + 8) * 128 + (x + 127) % 128] > 0.0:
			joint_columns_b.append(x)
	_check(joint_columns_a.size() == 4 and joint_columns_b.size() == 4, "brick: four joints per course (%d/%d)" % [joint_columns_a.size(), joint_columns_b.size()])
	var shared := 0
	for column in joint_columns_a:
		if column in joint_columns_b:
			shared += 1
	_check(shared == 0, "brick: running bond, no vertical joint continues through the next course")

	# style wiring: desktop gets normals for the three kinds, never for the others
	var previous_touch := OS.get_environment("OXENWAR_FORCE_TOUCH")
	OS.set_environment("OXENWAR_FORCE_TOUCH", "0")
	if not DisplayServer.is_touchscreen_available():
		for kind in ["brick", "stone", "cobble"]:
			_check(STYLE.normal_texture(kind) != null, kind + ": desktop has a normal map")
		_check(STYLE.normal_texture("wood") == null and STYLE.normal_texture("plaster") == null, "other kinds stay flat")
		var material := StandardMaterial3D.new()
		STYLE.texture_material(material, "brick")
		_check(material.normal_enabled and material.uv1_triplanar and material.uv1_world_triplanar, "brick material: normal map on a world triplanar mapping")
		# the batcher merges two normal-mapped boxes into one mesh with tangents that follow the projection axes
		var holder := Node3D.new()
		root.add_child(holder)
		for i in range(2):
			var piece := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(2, 2, 2)
			piece.mesh = box
			var piece_material := StandardMaterial3D.new()
			STYLE.texture_material(piece_material, "brick")
			piece_material.albedo_color = Color.WHITE if i == 0 else Color("9C5A47")
			piece.material_override = piece_material
			piece.position = Vector3(i * 3.0, 1.0, 0.0)
			holder.add_child(piece)
		var result: Dictionary = BATCH.merge_static(holder)
		_check(result.merged == 2 and result.batches == 1, "batcher merges normal-mapped triplanar pieces (%s)" % str(result))
		var merged := holder.get_child(holder.get_child_count() - 1) as MeshInstance3D
		var arrays := merged.mesh.surface_get_arrays(0)
		_check(arrays[Mesh.ARRAY_TANGENT] != null and (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size() == (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 4, "merged mesh carries one tangent per vertex")
		holder.queue_free()
	var top: Array = BATCH.triplanar_tangent(Vector3.UP)
	var back: Array = BATCH.triplanar_tangent(Vector3.BACK)
	var east: Array = BATCH.triplanar_tangent(Vector3.RIGHT)
	_check(top == [1.0, 0.0, 0.0, 1.0] and back == [1.0, 0.0, 0.0, 1.0] and east == [0.0, 0.0, -1.0, 1.0], "tangent table matches the triplanar axes")
	_check(BATCH.triplanar_tangent(Vector3.DOWN)[3] == -1.0 and BATCH.triplanar_tangent(Vector3.LEFT)[3] == -1.0, "opposite faces flip handedness")
	# phone profile: no normal maps
	OS.set_environment("OXENWAR_FORCE_TOUCH", "1")
	for kind in ["brick", "stone", "cobble"]:
		_check(STYLE.normal_texture(kind) == null, kind + ": phone profile skips the normal map")
	OS.set_environment("OXENWAR_FORCE_TOUCH", previous_touch)

	if failures.is_empty():
		print("Wall texture tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
