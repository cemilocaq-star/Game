extends SceneTree
## Prints how much brick / stone / cobble surface the built Citadel has (what a relief pass would cover).
const STYLE := preload("res://scripts/maps/citadel_style.gd")
const MAP_WORLD := preload("res://scripts/map_world_builder.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var world: Node3D = MAP_WORLD.build(holder, 0)
	var kinds := ["brick", "stone", "cobble"]
	var wall := {}
	var top := {}
	var count := {}
	var rotated := {}
	var nonbox := {}
	for k in kinds:
		wall[k] = 0.0; top[k] = 0.0; count[k] = 0; rotated[k] = 0; nonbox[k] = 0
	var stack: Array = [world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var m := n as MeshInstance3D
		if m == null or m.material_override == null:
			continue
		var mat := m.material_override as StandardMaterial3D
		if mat == null or mat.albedo_texture == null:
			continue
		for k in kinds:
			if mat.albedo_texture == STYLE.texture(k):
				if not (m.mesh is BoxMesh):
					nonbox[k] += 1
					continue
				var s: Vector3 = (m.mesh as BoxMesh).size * m.global_transform.basis.get_scale()
				var upright := m.global_transform.basis.y.dot(Vector3.UP) > 0.99
				if not upright:
					rotated[k] += 1
				count[k] += 1
				wall[k] += 2.0 * (s.x + s.z) * s.y
				top[k] += s.x * s.z
	print("count ", count)
	print("wall m2 ", wall)
	print("top m2 ", top)
	print("rotated ", rotated, " nonbox ", nonbox)
	quit()
