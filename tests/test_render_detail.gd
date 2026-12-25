extends SceneTree
## Quality tiers and map culling: what each tier switches on, the crowd share, occluders that stay inside their
## boxes, and that hiding things from the camera changes nothing in the simulation.
const GRAPHICS := preload("res://scripts/graphics_manager.gd")
const TOWN := preload("res://scripts/ox/ox_town.gd")
const CROWD := preload("res://scripts/ox/ox_crowd.gd")
const WORLD := preload("res://scripts/map_world_builder.gd")
const OCCLUDERS := preload("res://scripts/map_occluders.gd")

var failures: Array[String] = []


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_tiers()
	await _crowd()
	await _occluders()
	await _culling_and_physics()
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("PASS: render detail (tiers, phone profile, crowd share, occluders, culling leaves physics alone)")
	quit(0 if failures.is_empty() else 1)


func _tiers() -> void:
	for quality: String in ["LOW", "MEDIUM", "HIGH", "ULTRA"]:
		var desktop := GRAPHICS.settings_for(quality, false)
		var phone := GRAPHICS.settings_for(quality, true)
		_check(float(desktop.render_scale) == 1.0, "%s: a PC draws at full resolution" % quality)
		_check(float(phone.render_scale) <= 1.0 and float(phone.render_scale) >= 0.75, "%s: a phone never drops below three quarters" % quality)
		_check(int(phone.shadow_splits) <= int(desktop.shadow_splits) and float(phone.shadow_distance) <= float(desktop.shadow_distance), "%s: phone shadows are never dearer" % quality)
		_check(not bool(phone.glow), "%s: no glow pass on phones" % quality)
		_check(float(desktop.crowd) >= 0.5, "%s: the tribunes are never emptied" % quality)
	_check(not bool(GRAPHICS.settings_for("MEDIUM", false).shadows) and bool(GRAPHICS.settings_for("HIGH", true).shadows), "shadows belong to the high tiers")


func _crowd() -> void:
	var crowd := CROWD.new()
	root.add_child(crowd)
	crowd.setup(1.0)
	await process_frame
	var multimesh: MultiMesh = (crowd.get_node("Crowd_blue") as MultiMeshInstance3D).multimesh
	crowd.set_detail(0.5)
	_check(multimesh.visible_instance_count == int(round(multimesh.instance_count * 0.5)), "half detail draws half the spectators")
	# The half that is drawn still covers the whole length of the stand and every tier.
	var spectators: Array = CROWD.layout("blue", 1.0)
	var low := 1000.0
	var high := -1000.0
	var tiers := {}
	for index in range(multimesh.visible_instance_count):
		var at: Vector3 = (spectators[index][0] as Transform3D).origin
		low = minf(low, at.z)
		high = maxf(high, at.z)
		tiers[snappedf(at.y, 0.1)] = true
	_check(low < -38.0 and high > 38.0 and tiers.size() == CROWD.TIERS - CROWD.FIRST_POPULATED_TIER, "thinning is even (z %.0f..%.0f, %d tiers)" % [low, high, tiers.size()])
	crowd.set_detail(1.0)
	_check(multimesh.visible_instance_count == -1, "full detail draws everyone")
	crowd.queue_free()
	await process_frame


func _occluders() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var world := WORLD.build(host, 0)
	var result := OCCLUDERS.build(host, [world])
	_check(int(result.boxes) > 50, "the walls and houses occlude (%d boxes)" % int(result.boxes))
	var occluder := (result.node as OccluderInstance3D).occluder as ArrayOccluder3D
	# Every occluder box must lie inside a solid collision box, or it could hide something that is in view.
	var solids: Array = []
	for shape: CollisionShape3D in world.find_children("*", "CollisionShape3D", true, false):
		if shape.shape is BoxShape3D:
			solids.append([shape.global_transform.affine_inverse(), (shape.shape as BoxShape3D).size * 0.5])
	var vertices := occluder.vertices
	var outside := 0
	for first in range(0, vertices.size(), 8):
		var inside := false
		for solid: Array in solids:
			var all := true
			for corner in range(8):
				var local: Vector3 = (solid[0] as Transform3D) * vertices[first + corner]
				var half: Vector3 = solid[1]
				if absf(local.x) > half.x + 0.001 or absf(local.y) > half.y + 0.001 or absf(local.z) > half.z + 0.001:
					all = false
					break
			if all:
				inside = true
				break
		if not inside:
			outside += 1
	_check(outside == 0, "%d occluders stick out of their solid box" % outside)
	print("OCCLUDERS boxes=%d" % int(result.boxes))
	host.free()


## Occlusion and frustum culling decide what is drawn. A body behind a wall, or behind the camera, is still hit by
## rays and still moves exactly as with culling off.
func _culling_and_physics() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var camera := Camera3D.new()
	host.add_child(camera)
	camera.current = true
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 6, 0.5)
	wall_shape.shape = box
	wall.add_child(wall_shape)
	wall.position = Vector3(0, 0, -5)
	host.add_child(wall)
	var target := StaticBody3D.new()
	var target_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	target_shape.shape = sphere
	target.add_child(target_shape)
	target.position = Vector3(0, 0, -12)
	host.add_child(target)
	var results := []
	for culling: bool in [true, false]:
		root.use_occlusion_culling = culling
		for i in 3:
			await physics_frame
		var space := host.get_world_3d().direct_space_state
		var behind := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 0, -8), Vector3(0, 0, -20)))
		var blocked := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3(0, 0, -20)))
		results.append([behind.get("collider") == target, blocked.get("collider") == wall])
	_check(results[0] == [true, true] and results[1] == results[0], "rays hit the same things with culling on and off %s" % str(results))
	host.free()
