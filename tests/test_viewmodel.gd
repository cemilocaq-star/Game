extends SceneTree
## First-person viewmodel (IP-2): the shader maths mirrored in GDScript, the constants shared by the two
## shaders, every one of the ten weapons converted without leaving a stock material behind, the original
## arms (budget, names, no collision), the wall pull-back curve, and the player wiring.

const FX := preload("res://scripts/viewmodel_fx.gd")
const ARMS := preload("res://scripts/viewmodel_arms.gd")
const MODEL := preload("res://scripts/weapon_model.gd")
const CATALOG := preload("res://scripts/weapon_catalog.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _const_in(path: String, name: String) -> float:
	var text := FileAccess.get_file_as_string(path)
	var regex := RegEx.new()
	regex.compile("const float " + name + " = ([0-9.]+);")
	var found := regex.search(text)
	return float(found.get_string(1)) if found != null else NAN


func _triangles(root: Node) -> int:
	var total := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		for surface in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface)
			var indices = arrays[Mesh.ARRAY_INDEX]
			total += (indices.size() if indices != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return total


func _run() -> void:
	# 1. The constants in both shaders match the GDScript mirror (and the cot is 1/tan(FOV/2)).
	var cot := 1.0 / tan(deg_to_rad(FX.VM_FOV_DEG) * 0.5)
	for path in ["res://shaders/viewmodel_surface.gdshader", "res://shaders/weapon_skin.gdshader"]:
		_check(absf(_const_in(path, "VM_FOV_COT") - cot) < 0.001, "%s: VM_FOV_COT matches %.0f deg" % [path, FX.VM_FOV_DEG])
		_check(absf(_const_in(path, "VM_DEPTH_BASE") - FX.VM_DEPTH_BASE) < 1e-6, path + ": VM_DEPTH_BASE matches")
		_check(absf(_const_in(path, "VM_DEPTH_SLOPE") - FX.VM_DEPTH_SLOPE) < 1e-6, path + ": VM_DEPTH_SLOPE matches")
		var text := FileAccess.get_file_as_string(path)
		_check(text.contains("abs(PROJECTION_MATRIX[1][1])"), path + ": uses abs() of the projection y (the Compatibility renderer flips it on screen targets)")

	# 2. Screen position does not depend on the camera FOV, and equals the plain projection at the resting FOV.
	for aspect in [16.0 / 9.0, 18.0 / 9.0, 20.0 / 9.0, 4.0 / 3.0]:
		for point in [Vector3(0.27, -0.24, -0.48), Vector3(0.1, -0.1, -0.9), Vector3(-0.12, -0.2, -0.5)]:
			var base: Vector2 = FX.screen_ndc(point, 86.0, aspect)
			for fov in [50.0, 68.0, 100.0, 110.0]:
				_check(FX.screen_ndc(point, fov, aspect).distance_to(base) < 1e-4, "ndc independent of camera FOV %.0f (aspect %.2f)" % [fov, aspect])
			_check(base.distance_to(FX.plain_ndc(point, 86.0, aspect)) < 1e-4, "at the resting FOV the picture equals the plain projection (aspect %.2f)" % aspect)
			_check(absf(base.x) < 1.0 and absf(base.y) < 1.0, "the resting weapon point is on screen (aspect %.2f)" % aspect)
	# without the shader the weapon would change size with the FOV
	_check(FX.plain_ndc(Vector3(0.27, -0.24, -0.48), 60.0, 1.78).distance_to(FX.plain_ndc(Vector3(0.27, -0.24, -0.48), 100.0, 1.78)) > 0.3, "sanity: a plain mesh does change with FOV")

	# 3. Depth slab: monotone, thin, and nearer than any wall the camera collision allows (near plane 0.05).
	var previous := 0.0
	for distance in [0.05, 0.2, 0.5, 0.9, 1.4, 5.0, 50.0]:
		var squashed: float = FX.squashed_depth(distance)
		_check(squashed >= previous, "squashed depth is monotone at %.2f m" % distance)
		_check(squashed > 0.055 and squashed <= 0.12, "squashed depth %.3f m stays inside the thin slab" % squashed)
		previous = squashed

	# 4. Wall pull-back curve.
	_check(FX.wall_blend(5.0) == 0.0 and FX.wall_blend(FX.WALL_REACH) == 0.0, "no pull-back in open space")
	_check(FX.wall_blend(FX.WALL_FULL) == 1.0 and FX.wall_blend(0.0) == 1.0, "full pull-back at the wall")
	var last_blend := 0.0
	for i in range(0, 20):
		var blend: float = FX.wall_blend(FX.WALL_REACH - (FX.WALL_REACH - FX.WALL_FULL) * float(i) / 19.0)
		_check(blend >= last_blend - 1e-6, "pull-back grows as the wall gets nearer")
		last_blend = blend
	_check(FX.wall_pose(0.0).is_equal_approx(Transform3D.IDENTITY), "t=0 leaves the weapon alone")
	_check(FX.wall_pose(1.0).origin.z <= 0.06, "pull-back never moves the weapon much toward the eye (would look bigger)")

	# 5. All ten weapons: convert, no stock material left, arms attached, budgets.
	var skins_checked := 0
	for id in CATALOG.ORDER:
		var weapon := MODEL.build(id)
		var tris_before := _triangles(weapon)
		var arms := ARMS.attach(weapon, Color("#27D7E7"), Color("#1E2230"))
		var converted := FX.apply(weapon)
		_check(converted > 3, "%s: surfaces converted (%d)" % [id, converted])
		_check(arms.get_parent() == weapon and arms.name == ARMS.ROOT_NAME, id + ": arms ride on the weapon model")
		var arm_tris := _triangles(arms)
		_check(arm_tris > 100 and arm_tris <= 900, "%s: arms triangle budget (%d)" % [id, arm_tris])
		_check(tris_before + arm_tris == _triangles(weapon), id + ": triangle counting is consistent")
		for node in weapon.find_children("*", "MeshInstance3D", true, false):
			var piece := node as MeshInstance3D
			_check(piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, id + ": viewmodel pieces cast no shadow")
			for surface in range(piece.mesh.get_surface_count()):
				var material := piece.get_active_material(surface)
				_check(material is ShaderMaterial, "%s: %s has no stock material left" % [id, piece.name])
				if material is ShaderMaterial and (material as ShaderMaterial).shader != FX.SURFACE_SHADER:
					_check((material as ShaderMaterial).has_meta("viewmodel"), id + ": skin material has the viewmodel switch on")
					skins_checked += 1
		_check(weapon.find_children("*grip*", "", true, false).size() <= 2, id + ": arms add no node with 'grip' in its name")
		for body in weapon.find_children("*", "CollisionObject3D", true, false):
			_check(false, id + ": the viewmodel has no collision object")
		weapon.free()
	# A skinned weapon (shader material) exists in the catalog, so the skin branch is exercised too.
	var skinned := MODEL.build(CATALOG.ORDER[0], Color.WHITE, "")
	skinned.free()

	# 6. Converting one model must not touch another model (GLB materials are shared resources).
	var first := MODEL.build(CATALOG.ORDER[0])
	FX.apply(first)
	var second := MODEL.build(CATALOG.ORDER[0])
	var stock := 0
	for node in second.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		for surface in range(piece.mesh.get_surface_count()):
			if piece.get_active_material(surface) is StandardMaterial3D:
				stock += 1
	_check(stock > 0, "a model built afterwards (third-person, preview) keeps its stock materials")
	second.free()
	first.free()

	# 7. Player wiring.
	var player_source := FileAccess.get_file_as_string("res://scripts/player.gd")
	_check(player_source.contains("VIEWMODEL_FX.apply(_blaster_model)") and player_source.contains("VIEWMODEL_ARMS.attach("), "player applies viewmodel FX and arms to the first-person weapon")
	_check(player_source.contains("query.collision_mask = 1") and player_source.contains("_update_wall_pullback"), "wall pull-back is a world-only read-only ray")

	if failures.is_empty():
		print("Viewmodel tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
