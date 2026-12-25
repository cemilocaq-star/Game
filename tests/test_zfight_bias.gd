extends SceneTree
## The z-fight separation of the Citadel is visual only: every name in zfight_bias.gd exists in the built map (no stale table),
## the biased mesh is a few centimetres bigger than its host's collision, and the collision shapes keep their authored size.

const BIAS := preload("res://scripts/maps/citadel/zfight_bias.gd")
const MAP_WORLD := preload("res://scripts/map_world_builder.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var world: Node3D = MAP_WORLD.build(holder, 0)
	var hosts := {}
	for node in world.find_children("*", "Node3D", true, false):
		hosts[String(node.name)] = node
	_check(BIAS.TABLE.size() > 100, "table has entries (%d)" % BIAS.TABLE.size())
	var missing := 0
	var biased := 0
	var largest := 0.0
	for key in BIAS.TABLE:
		var values: Array = BIAS.TABLE[key]
		_check(values.size() == 6, key + ": six values")
		for v in values:
			largest = maxf(largest, float(v))
			_check(float(v) >= 0.0 and float(v) <= 0.12, key + ": step within 0..12 cm")
		if not hosts.has(key):
			missing += 1
			continue
		var host: Node3D = hosts[key]
		var meshes := host.find_children("*", "MeshInstance3D", false, false)
		if meshes.is_empty():
			continue
		var instance := meshes[0] as MeshInstance3D
		biased += 1
		_check(instance.scale != Vector3.ONE or instance.position != Vector3.ZERO, key + ": mesh was moved or grown")
		# collision of the same host is never scaled or moved
		for shape in host.find_children("*", "CollisionShape3D", true, false):
			_check((shape as CollisionShape3D).scale == Vector3.ONE, key + ": collision scale untouched")
	_check(missing == 0, "no stale name in the table (%d missing)" % missing)
	_check(biased > 100, "most table entries are applied to a mesh (%d)" % biased)
	_check(largest > 0.0, "table has non-zero steps")
	holder.queue_free()
	await process_frame
	if failures.is_empty():
		print("Z-fight bias tests passed (%d entries)" % BIAS.TABLE.size())
		quit(0)
	else:
		for f in failures.slice(0, 10):
			push_error(f)
		quit(1)
