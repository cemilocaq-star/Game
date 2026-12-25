extends SceneTree
## IP-7: level-of-detail chains of water and spray (the characters' chain is checked in test_art_direction.gd). Checks, on the real Citadel:
## the ripple surface has a flat twin that takes over exactly where it ends, falls / spray discs / foam stop at the profile's range,
## the weir crest (a water surface) keeps drawing, phone and range 0 build nothing extra, and the spray pool's reach is bounded.

const WATER := preload("res://scripts/maps/water_visuals.gd")
const FX := preload("res://scripts/maps/water_effects.gd")
const GRAPHICS := preload("res://scripts/graphics_manager.gd")
const MAP_WORLD := preload("res://scripts/map_world_builder.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _surface_pieces(world: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in world.find_children("*Water*", "Node3D", true, false):
		if node.name == WATER.ROOT_NAME:
			continue
		for child in node.get_children():
			if child is MeshInstance3D:
				out.append(child)
	return out


func _is_twin(piece: Node) -> bool:
	return String(piece.name).begins_with(WATER.FAR_PREFIX)


func _twin_of(piece: Node) -> MeshInstance3D:
	return instance_from_id(int(piece.get_meta("water_twin", 0))) as MeshInstance3D


func _original_of(twin: Node) -> MeshInstance3D:
	return instance_from_id(int(twin.get_meta("twin_of", 0))) as MeshInstance3D


func _build() -> Node3D:
	var holder := Node3D.new()
	root.add_child(holder)
	return MAP_WORLD.build(holder, 0)


func _run() -> void:
	# --- profile ranges grow with the tier
	var ranges := {}
	for quality in ["LOW", "MEDIUM", "HIGH"]:
		ranges[quality] = float(GRAPHICS.settings_for(quality, quality != "HIGH").water_detail_range)
	_check(ranges.LOW < ranges.MEDIUM and ranges.MEDIUM < ranges.HIGH, "water detail range grows with the tier %s" % str(ranges))

	# --- desktop with ripple: twins
	var world := _build()
	var result: Dictionary = WATER.apply(world, false, 75.0)
	var near_count := 0
	var far_count := 0
	for piece in _surface_pieces(world):
		if _is_twin(piece):
			far_count += 1
			_check(is_equal_approx(piece.visibility_range_begin, 75.0 * WATER.RIPPLE_SHARE) and piece.visibility_range_end == 0.0, "%s: flat twin takes over at %.0f m and has no end" % [piece.name, 75.0 * WATER.RIPPLE_SHARE])
			_check((piece.material_override as ShaderMaterial).get_shader_parameter("ripple") == 0.0, "%s: the twin has no ripple" % piece.name)
			var near := _original_of(piece)
			_check(near != null and near.mesh == piece.mesh and near.transform.is_equal_approx(piece.transform), "%s: same mesh and transform as the near piece" % piece.name)
		else:
			near_count += 1
			_check(is_equal_approx(piece.visibility_range_end, 75.0 * WATER.RIPPLE_SHARE) and piece.visibility_range_begin == 0.0, "%s: ripple surface ends at %.0f m" % [piece.name, 75.0 * WATER.RIPPLE_SHARE])
			_check((piece.material_override as ShaderMaterial).get_shader_parameter("ripple") == 1.0, "%s: near piece keeps the ripple" % piece.name)
	_check(near_count >= 5 and far_count == near_count, "every water surface has a twin (%d near, %d far)" % [near_count, far_count])
	_check(int(result.surfaces) == near_count, "reported surfaces are the near pieces")
	# exactly one of the pair is drawn at any distance
	for distance in [0.0, 20.0, 44.9, 45.0, 60.0, 200.0]:
		for piece in _surface_pieces(world):
			if _is_twin(piece):
				continue
			var twin := _twin_of(piece)
			var drawn := 0
			for candidate in [piece, twin]:
				if distance >= candidate.visibility_range_begin and (candidate.visibility_range_end <= 0.0 or distance < candidate.visibility_range_end):
					drawn += 1
			_check(drawn == 1, "%s: exactly one of near/far at %.1f m (got %d)" % [piece.name, distance, drawn])
	var group := world.get_node(WATER.ROOT_NAME)
	var effects := 0
	for effect in group.find_children("*", "MeshInstance3D", true, false):
		if effect.name == "Crest":
			_check((effect as MeshInstance3D).visibility_range_end == 0.0, "weir crest keeps drawing")
		else:
			effects += 1
			_check(is_equal_approx((effect as MeshInstance3D).visibility_range_end, 75.0), "%s/%s ends at the water detail range" % [effect.get_parent().name, effect.name])
	_check(effects >= 4, "fountain and weir effect pieces found (%d)" % effects)

	# --- phone: flat surfaces already, no twins; the effect pieces still stop at the range
	var phone_world := _build()
	WATER.apply(phone_world, true, 45.0)
	var twins := 0
	for piece in _surface_pieces(phone_world):
		if _is_twin(piece):
			twins += 1
		_check(piece.visibility_range_end == 0.0 or _is_twin(piece), "phone surface %s has no range" % piece.name)
	_check(twins == 0, "phone builds no twins")
	for effect in phone_world.get_node(WATER.ROOT_NAME).find_children("*", "MeshInstance3D", true, false):
		if effect.name != "Crest":
			_check(is_equal_approx((effect as MeshInstance3D).visibility_range_end, 45.0), "phone effect pieces stop at 45 m")

	# --- range 0 = the old behaviour
	var plain := _build()
	WATER.apply(plain, false, 0.0)
	for piece in _surface_pieces(plain):
		_check(not _is_twin(piece) and piece.visibility_range_end == 0.0, "range 0 adds no twin and no range")
	for effect in plain.get_node(WATER.ROOT_NAME).find_children("*", "MeshInstance3D", true, false):
		_check((effect as MeshInstance3D).visibility_range_end == 0.0, "range 0: effect pieces always drawn")

	# --- apply twice does not stack twins
	WATER.apply(world, false, 75.0)
	var twin_total := 0
	for piece in _surface_pieces(world):
		if _is_twin(piece):
			twin_total += 1
	_check(twin_total == far_count, "a second apply keeps one twin per surface (%d vs %d)" % [twin_total, far_count])

	# --- particles: bounded reach, idle systems hidden
	var fx: Node3D = FX.attach(world, GRAPHICS.settings_for("MEDIUM", true))
	for child in fx.get_children():
		if child is CPUParticles3D:
			var system := child as CPUParticles3D
			_check(system.visibility_range_end > FX.SPRAY_RANGE and system.visibility_range_end <= FX.SPRAY_RANGE + 10.0, "spray system culled just beyond its range (%.0f)" % system.visibility_range_end)
			_check(not system.visible and not system.emitting, "idle spray system is hidden and not emitting")
	var totals := {}
	for quality in ["LOW", "MEDIUM", "HIGH"]:
		var limits: Dictionary = GRAPHICS.settings_for(quality, true)
		totals[quality] = int(limits.splash_systems) * int(limits.splash_amount)
	_check(totals.LOW < totals.MEDIUM and totals.MEDIUM < totals.HIGH, "particle ceiling grows with the tier %s" % str(totals))

	print("LOD CHAINS TEST %s (%d failures)" % ["PASS" if failures.is_empty() else "FAIL", failures.size()])
	for failure in failures:
		print("  FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
