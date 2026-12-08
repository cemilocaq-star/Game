extends SceneTree
## Finds the empty parts of the Citadel: builds the map, rasterises everything that stands on the ground into a
## 1 m grid and reports where the nearest object is further away than a player ever needs to cross without cover.
## Output: the largest empty circles (centre and radius), the share of the floor that is more than 6, 8 and 10 m
## from the nearest object, and a PNG of the distance field (OXENWAR_CAPTURE_DIR). No display needed.
##   godot --headless --path . --script tools/qa/measure_map_emptiness.gd
## Optional: OXENWAR_EMPTY_MIN=7.0 sets the radius of the circles that are listed (default 6.5 m).

const MAP := preload("res://scripts/maps/map_citadel.gd")
const CELL := 1.0
## Ground objects: they start below head height and stand at least this high (low kerbs and paving do not count).
const MIN_TOP := 0.45
const MAX_BOTTOM := 2.2


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	MAP.build(root, true)
	var size: Vector2 = MAP.SIZE
	var cols := int(size.x / CELL)
	var rows := int(size.y / CELL)
	var occupied := PackedByteArray()
	occupied.resize(cols * rows)
	var objects := 0
	for node in _descendants(root):
		var mesh_node := node as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var box := mesh_node.global_transform * mesh_node.mesh.get_aabb()
		if box.end.y < MIN_TOP or box.position.y > MAX_BOTTOM:
			continue
		objects += 1
		var x0 := clampi(int(floor((box.position.x + size.x * 0.5) / CELL)), 0, cols - 1)
		var x1 := clampi(int(floor((box.end.x + size.x * 0.5) / CELL)), 0, cols - 1)
		var z0 := clampi(int(floor((box.position.z + size.y * 0.5) / CELL)), 0, rows - 1)
		var z1 := clampi(int(floor((box.end.z + size.y * 0.5) / CELL)), 0, rows - 1)
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				occupied[z * cols + x] = 1
	# Distance (in cells) to the nearest object: two-pass chamfer transform.
	var far := 9999.0
	var dist := PackedFloat32Array()
	dist.resize(cols * rows)
	for i in range(cols * rows):
		dist[i] = 0.0 if occupied[i] == 1 else far
	var diag := 1.41421356
	for z in range(rows):
		for x in range(cols):
			var i := z * cols + x
			var d := dist[i]
			if x > 0: d = minf(d, dist[i - 1] + 1.0)
			if z > 0: d = minf(d, dist[i - cols] + 1.0)
			if x > 0 and z > 0: d = minf(d, dist[i - cols - 1] + diag)
			if x < cols - 1 and z > 0: d = minf(d, dist[i - cols + 1] + diag)
			dist[i] = d
	for z in range(rows - 1, -1, -1):
		for x in range(cols - 1, -1, -1):
			var i := z * cols + x
			var d := dist[i]
			if x < cols - 1: d = minf(d, dist[i + 1] + 1.0)
			if z < rows - 1: d = minf(d, dist[i + cols] + 1.0)
			if x < cols - 1 and z < rows - 1: d = minf(d, dist[i + cols + 1] + diag)
			if x > 0 and z < rows - 1: d = minf(d, dist[i + cols - 1] + diag)
			dist[i] = d
	var free := 0
	var beyond := {6.0: 0, 8.0: 0, 10.0: 0}
	for i in range(cols * rows):
		if occupied[i] == 1:
			continue
		free += 1
		for limit in beyond.keys():
			if dist[i] * CELL > limit:
				beyond[limit] += 1
	print("EMPTY objects=%d grid=%dx%d free_cells=%d" % [objects, cols, rows, free])
	for limit in beyond.keys():
		print("EMPTY share of free floor more than %.0f m from any object: %.1f %%" % [limit, 100.0 * float(beyond[limit]) / float(maxi(free, 1))])
	# Largest empty circles: pick the maximum, blank everything within its radius, repeat.
	var min_radius := 6.5
	if OS.get_environment("OXENWAR_EMPTY_MIN") != "":
		min_radius = float(OS.get_environment("OXENWAR_EMPTY_MIN"))
	var work := dist.duplicate()
	var found := 0
	while found < 14:
		var best := -1
		var best_value := 0.0
		for i in range(cols * rows):
			if work[i] > best_value:
				best_value = work[i]
				best = i
		if best < 0 or best_value * CELL < min_radius:
			break
		var cx := best % cols
		var cz := best / cols
		var world_x := (float(cx) + 0.5) * CELL - size.x * 0.5
		var world_z := (float(cz) + 0.5) * CELL - size.y * 0.5
		print("EMPTY circle %d: centre (%.1f, %.1f) radius %.1f m" % [found + 1, world_x, world_z, best_value * CELL])
		var r := int(ceil(best_value)) + 2
		for z in range(maxi(0, cz - r), mini(rows, cz + r + 1)):
			for x in range(maxi(0, cx - r), mini(cols, cx + r + 1)):
				if Vector2(x - cx, z - cz).length() <= best_value + 1.5:
					work[z * cols + x] = 0.0
		found += 1
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		var image := Image.create(cols, rows, false, Image.FORMAT_RGB8)
		for z in range(rows):
			for x in range(cols):
				var i := z * cols + x
				if occupied[i] == 1:
					image.set_pixel(x, z, Color(0.1, 0.1, 0.12))
				else:
					var t := clampf(dist[i] * CELL / 10.0, 0.0, 1.0)
					image.set_pixel(x, z, Color(t, 0.45 * (1.0 - t) + 0.2, 1.0 - t))
		image.resize(cols * 6, rows * 6, Image.INTERPOLATE_NEAREST)
		image.save_png(out.path_join("citadel_empty_field.png"))
	root.queue_free()
	quit(0)


func _descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	for child in node.get_children():
		result.append(child)
		result.append_array(_descendants(child))
	return result
