extends SceneTree
## Brick / ashlar / paving relief (maps/relief_visuals.gd): real geometry on the texture's own unit grid, bounded by range, no collision.
const MAP_WORLD := preload("res://scripts/map_world_builder.gd")
const RELIEF := preload("res://scripts/maps/relief_visuals.gd")
const WALL_TEXTURES := preload("res://scripts/maps/wall_textures.gd")
const STYLE := preload("res://scripts/maps/citadel_style.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func _check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", text)
func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var world: Node3D = MAP_WORLD.build(holder, 0)
	var bodies_before := _count(world, "CollisionObject3D")
	var relief: Node3D = RELIEF.attach(world, {"relief_range": 0.0})
	print("faces ", relief.faces.size(), " boxes ", relief.boxes.size())
	_check(relief.faces.size() > 500, "faces scanned")
	relief.update_now(Vector3(0, 1.6, 20))
	_check(relief.cells.is_empty(), "range 0 builds nothing")
	relief.configure({"relief_range": 12.0})
	var at := Vector3(0, 1.6, 20)
	var built := 0
	for i in range(6):
		built += relief.update_now(at)
	print("cells ", relief.cells.size(), " instances ", relief.instance_count())
	_check(relief.cells.size() > 0 and relief.instance_count() > 0, "cells built near the camera")
	# tris per instance 10, draws = multimeshes
	var draws := 0
	var worst_cell := 0
	for cell in relief.cells.values():
		draws += cell.get_child_count()
		worst_cell = maxi(worst_cell, int(cell.get_meta("instances")))
	print("draws ", draws, " worst cell instances ", worst_cell)
	# No physics, no lights, no shadows
	_check(_count(relief, "CollisionObject3D") == 0 and _count(relief, "Light3D") == 0, "no collision objects or lights")
	_check(_count(world, "CollisionObject3D") == bodies_before, "collision objects unchanged")
	for cell in relief.cells.values():
		for unit in cell.get_children():
			_check((unit as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no shadow casting")
	# larger range, more; far camera frees
	var near_count: int = relief.instance_count()
	relief.configure({"relief_range": 30.0})
	for i in range(30):
		relief.update_now(at)
	_check(relief.instance_count() > near_count, "bigger range builds more (%d > %d)" % [relief.instance_count(), near_count])
	for i in range(40):
		relief.update_now(Vector3(900, 1.6, 900), 64)
	_check(relief.cells.is_empty() and relief.instance_count() == 0, "far camera frees every cell")
	# texture alignment: unit rects from units() sit on texture bodies, joints in between
	for kind in ["brick", "stone", "cobble"]:
		var generated: Dictionary = WALL_TEXTURES.generate(kind)
		var height: PackedFloat32Array = generated.height
		var rects := WALL_TEXTURES.units(kind)
		var inside := 0
		var outside_mortar := 0
		var samples := 0
		for rect in rects:
			var cx := int(rect.position.x + rect.size.x * 0.5)
			var cy := int(rect.position.y + rect.size.y * 0.5)
			samples += 1
			if height[posmod(cy, 128) * 128 + posmod(cx, 128)] > 0.05:
				inside += 1
			# one pixel outside the body toward lower x and lower y is the joint
			var jx := int(rect.position.x) - 1
			var jy := int(rect.position.y + rect.size.y * 0.5)
			if height[posmod(jy, 128) * 128 + posmod(jx, 128)] < 0.05:
				outside_mortar += 1
		_check(inside == samples, "%s unit centres are on a raised body (%d/%d)" % [kind, inside, samples])
		_check(outside_mortar == samples, "%s units are bordered by joints (%d/%d)" % [kind, outside_mortar, samples])
		# bodies tile the plane: area share of the texture
		var area := 0.0
		for rect in rects:
			area += rect.size.x * rect.size.y
		_check(area > 128.0 * 128.0 * 0.7 and area < 128.0 * 128.0, "%s bodies cover 70..100 %% of the tile (%.0f)" % [kind, area / 163.84])
	relief.clear()
	print("relief tests: ", "PASS" if failures == 0 else "FAIL %d" % failures)
	quit(1 if failures > 0 else 0)
func _count(node: Node, cls: String) -> int:
	var n := 1 if node.is_class(cls) else 0
	for c in node.get_children():
		n += _count(c, cls)
	return n
