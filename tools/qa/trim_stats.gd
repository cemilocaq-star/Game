extends SceneTree
## Prints the trim pieces of the built Citadel by length class and by name prefix (what the trim pass found, for tuning).
const TRIM := preload("res://scripts/maps/trim_visuals.gd")
const MAP_WORLD := preload("res://scripts/map_world_builder.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var world: Node3D = MAP_WORLD.build(holder, 0)
	var result: Dictionary = TRIM.apply(world, 2)
	var lengths := {}
	var names := {}
	for piece in world.get_node(TRIM.ROOT_NAME).get_children():
		var s: Vector3 = (piece as Node3D).scale
		var l := maxf(s.x, s.z)
		var cls := "<2" if l < 2 else "2-4" if l < 4 else "4-8" if l < 8 else "8-16" if l < 16 else ">=16"
		var kind := String(piece.name).get_slice("_", 0)
		lengths[kind + " " + cls] = int(lengths.get(kind + " " + cls, 0)) + 1
		var pre := String(piece.name).get_slice("_", 1).rstrip("0123456789")
		names[pre] = int(names.get(pre, 0)) + 1
	print(result)
	print(lengths)
	var keys := names.keys()
	keys.sort_custom(func(a, b): return names[a] > names[b])
	for k in keys.slice(0, 25): print(k, " ", names[k])
	quit()
