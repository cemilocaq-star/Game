extends SceneTree
## IP-6: water and waterfalls. The look is pure rendering: shader materials on the existing water pieces, two flat waterfall
## sheets and a splash disc. Checks: every water piece gets the water shader, falls are added once (idempotent), nothing gains
## collision / lights / particles, shadows are off, the phone profile drops the ripple, noise tiles, shaders carry no screen/depth reads,
## and the real Citadel gets it without changing its collision shape count.

const WATER := preload("res://scripts/maps/water_visuals.gd")
const MAP_WORLD := preload("res://scripts/map_world_builder.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _fake_map() -> Node3D:
	var root := Node3D.new()
	for spec in [["CanalWater_a", false], ["CanalWater_b", false], ["FountWater_top", true], ["WellWater_0", true], ["Weir_crest", false]]:
		var host := Node3D.new()
		host.name = spec[0]
		root.add_child(host)
		var piece := MeshInstance3D.new()
		piece.name = spec[0] + "_mesh"
		if spec[1]:
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 1.0
			cylinder.bottom_radius = 1.0
			piece.mesh = cylinder
		else:
			var box := BoxMesh.new()
			box.size = Vector3(10, 0.1, 3)
			piece.mesh = box
		host.add_child(piece)
	return root


func _count_class(node: Node, cls: String) -> int:
	var count := 0
	for child in node.find_children("*", cls, true, false):
		count += 1
	return count


func _run() -> void:
	# --- fake map, desktop profile
	var fake := _fake_map()
	root.add_child(fake)
	var result: Dictionary = WATER.apply(fake, false)
	_check(result.surfaces == 4, "four water pieces get the shader (got %d)" % result.surfaces)
	_check(result.waterfalls == 2, "fountain cascade + weir overflow (got %d)" % result.waterfalls)
	for piece in fake.find_children("*Water*_mesh", "MeshInstance3D", true, false):
		var material := (piece as MeshInstance3D).material_override as ShaderMaterial
		_check(material != null and material.shader == WATER.SURFACE_SHADER, piece.name + ": water shader")
		_check((piece as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, piece.name + ": no shadow cast")
		if material != null:
			_check(is_equal_approx(float(material.get_shader_parameter("ripple")), 1.0), piece.name + ": desktop ripple on")
	_check(_count_class(fake, "CollisionObject3D") == 0 and _count_class(fake, "CollisionShape3D") == 0, "water look adds no collision")
	_check(_count_class(fake, "Light3D") == 0, "water look adds no lights")
	_check(_count_class(fake, "GPUParticles3D") == 0 and _count_class(fake, "CPUParticles3D") == 0, "water look adds no particles")
	var group := fake.get_node_or_null(WATER.ROOT_NAME)
	_check(group != null and fake.get_children().filter(func(n): return n.name == WATER.ROOT_NAME).size() == 1, "one WaterVisuals group")
	for mesh in group.find_children("*", "MeshInstance3D", true, false):
		_check((mesh as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, mesh.name + ": falls cast no shadow")
	# idempotent
	var again: Dictionary = WATER.apply(fake, false)
	_check(again.nodes == result.nodes and fake.get_children().filter(func(n): return n.name == WATER.ROOT_NAME).size() == 1, "apply twice -> still one group")
	# --- phone profile: no ripple
	WATER.apply(fake, true)
	var phone_material := (fake.find_children("*Water*_mesh", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_override as ShaderMaterial
	_check(is_equal_approx(float(phone_material.get_shader_parameter("ripple")), 0.0), "phone: ripple off")
	# --- time freezing helper
	WATER.freeze_time(fake, 3.5)
	_check(is_equal_approx(float(phone_material.get_shader_parameter("time_override")), 3.5), "freeze_time sets the shader clock")
	fake.queue_free()

	# --- shaders: static properties
	for path in ["res://shaders/water_surface.gdshader", "res://shaders/waterfall.gdshader", "res://shaders/water_splash.gdshader"]:
		var text := FileAccess.get_file_as_string(path)
		_check(not text.is_empty(), path + " readable")
		_check(not ("hint_screen_texture" in text or "hint_depth_texture" in text), path + ": no screen/depth texture read (mobile)")
		_check(text.contains("time_override"), path + ": deterministic clock hook")
	_check(FileAccess.get_file_as_string("res://shaders/waterfall.gdshader").contains("depth_draw_never"), "waterfall does not write depth")

	# --- noise texture is tileable
	var noise: ImageTexture = WATER.noise_texture()
	var image := noise.get_image()
	var w := image.get_width()
	var wrap_gap := 0.0
	var inner_gap := 0.0
	for y in range(w):
		wrap_gap += absf(image.get_pixel(0, y).r - image.get_pixel(w - 1, y).r)
		inner_gap += absf(image.get_pixel(w / 2, y).r - image.get_pixel(w / 2 + 1, y).r)
	_check(wrap_gap / w <= inner_gap / w * 1.5 + 0.02, "noise wraps seamlessly (edge %.3f vs inner %.3f)" % [wrap_gap / w, inner_gap / w])

	# --- wave map (RG tilt, B height) wraps seamlessly and is not flat
	var waves := WATER.wave_texture().get_image()
	var ww := waves.get_width()
	var wave_wrap := 0.0
	var wave_inner := 0.0
	var spread := 0.0
	for y in range(ww):
		wave_wrap += absf(waves.get_pixel(0, y).b - waves.get_pixel(ww - 1, y).b)
		wave_inner += absf(waves.get_pixel(ww / 2, y).b - waves.get_pixel(ww / 2 + 1, y).b)
		spread += absf(waves.get_pixel(y, y).r - 0.5)
	_check(wave_wrap / ww <= wave_inner / ww * 1.5 + 0.01, "wave map wraps seamlessly (edge %.4f vs inner %.4f)" % [wave_wrap / ww, wave_inner / ww])
	_check(spread / ww > 0.01, "wave map carries normal tilt (%.3f)" % (spread / ww))
	_check(WATER.noise_texture() != WATER.wave_texture(), "wave map is its own texture")

	# --- the fountain rim is a ring: the water inside it is visible from above, and the ring is wound outward
	var rim_holder := Node3D.new()
	root.add_child(rim_holder)
	var rim_world: Node3D = MAP_WORLD.build(rim_holder, 0)
	var rim := rim_world.find_child("FountRim_C", true, false)
	_check(rim != null, "FountRim exists")
	if rim != null:
		var rim_mesh := (rim.get_child(0) as MeshInstance3D).mesh as ArrayMesh
		var arrays := rim_mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var inner_min := 1.0
		var wrong := 0
		for i in range(0, verts.size(), 3):
			var n := (verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i]).normalized()
			var centre := (verts[i] + verts[i + 1] + verts[i + 2]) / 3.0
			var radial := Vector3(centre.x, 0.0, centre.z)
			if n.y > 0.9 or n.y < -0.9:
				wrong += 1 if n.y > 0.0 else 0          # top faces: clockwise from above gives a downward cross product
			else:
				var outward := n.dot(radial.normalized())
				# outer wall faces away from the centre, inner wall towards it; the cross product is the inward side of a clockwise triangle
				if radial.length() > 0.9:
					wrong += 1 if outward > 0.0 else 0
				else:
					wrong += 1 if outward < 0.0 else 0
			inner_min = minf(inner_min, Vector2(centre.x, centre.z).length())
		_check(inner_min < 0.85, "rim has a hole (inner face at %.2f of the radius)" % inner_min)
		_check(wrong == 0, "rim triangles are wound clockwise from outside (%d wrong)" % wrong)
		_check(rim.find_children("*", "CollisionObject3D", true, false).is_empty(), "rim has no collision")
	rim_holder.queue_free()

	# --- real Citadel: look applied, collision untouched
	var holder := Node3D.new()
	root.add_child(holder)
	var world: Node3D = MAP_WORLD.build(holder, 0)
	var shapes_before := _count_class(world, "CollisionShape3D")
	var applied: Dictionary = WATER.apply(world, false)
	_check(applied.surfaces >= 5, "Citadel: water pieces found (got %d)" % applied.surfaces)
	_check(applied.waterfalls == 2, "Citadel: both falls (got %d)" % applied.waterfalls)
	_check(_count_class(world, "CollisionShape3D") == shapes_before, "Citadel: collision shape count unchanged (%d)" % shapes_before)
	_check(_count_class(world.get_node(WATER.ROOT_NAME), "CollisionObject3D") == 0, "Citadel: falls have no collision")
	holder.queue_free()

	if failures.is_empty():
		print("Water visuals tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
