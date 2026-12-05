extends SceneTree
## Prints a top-down grid around a bomb site: '#' = ground hidden from the site, '.' = ground that sees it,
## ' ' = no walkable ground. Usage: godot --headless --script tools/qa/site_visibility_grid.gd -- A|B

const ANALYSIS := preload("res://scripts/map_flow_analysis.gd")
const LAYOUT := preload("res://scripts/arena_layout.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var site := "B"
	for arg in OS.get_cmdline_user_args():
		site = arg
	var holder := Node3D.new()
	root.add_child(holder)
	LAYOUT.build_collision(holder, 0)
	await physics_frame
	await physics_frame
	var analysis = ANALYSIS.new()
	analysis.half_x = LAYOUT.CITADEL.SIZE.x * 0.5
	analysis.half_z = LAYOUT.CITADEL.SIZE.y * 0.5
	analysis.build(root.get_world_3d().direct_space_state)
	var spawn := analysis.nearest_node(LAYOUT.spawn_position(0, "blue", 0))
	var members: Dictionary = analysis.strongly_connected_to(spawn).members
	var point: Vector3 = LAYOUT.objective_site(0, site)
	var eye := point + Vector3(0, 1.0, 0)
	var cells := {}
	for node: int in members.keys():
		var spot: Vector3 = analysis.positions[node]
		if spot.y > 2.4 or spot.y < -0.5:
			continue
		var key := Vector2i(int(roundf(spot.x / 2.0)), int(roundf((spot.z - point.z) / 2.0)))
		var flat := Vector2(spot.x - point.x, spot.z - point.z).length()
		var hidden := not analysis.has_line_of_sight(spot + Vector3(0, 1.6, 0), eye)
		var ring := flat >= 6.0 and flat <= 14.0
		var ch := ("#" if hidden else ".") if ring else ("x" if hidden else "-")
		cells[key] = ch if not cells.has(key) or ch == "." else cells[key]
	for gz in range(-10, 11):
		var line := "z%+4d " % (gz * 2)
		for gx in range(-14, 15):
			line += str(cells.get(Vector2i(gx, gz), " "))
		print(line)
	print("x from -28 to 28 step 2; site at centre row z+0")
	quit(0)
