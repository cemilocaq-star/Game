extends SceneTree
## Energy Core (Bomb Rush objective prop) checks: budget (<= 2000 triangles, ONE material, ONE surface), that every look
## is derived from the server snapshot only (same snapshot -> same look on every client), the seven-segment timer, the
## beat getting faster as the fuse burns, no collision / no gameplay nodes, and no dynamic light on phones.

const MODEL := preload("res://scripts/objective/energy_core_model.gd")
const VISUAL := preload("res://scripts/objective/energy_core_visual.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run_tests() -> void:
	_test_mesh_budget()
	_test_phase_mapping()
	_test_screen_and_segments()
	_test_beat_and_rise()
	_test_poses()
	_test_nodes()
	_test_clients_agree()
	if failures.is_empty():
		print("Energy core tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_mesh_budget() -> void:
	var mesh: ArrayMesh = MODEL.build()
	var triangles: int = MODEL.triangle_count(mesh)
	print("energy core triangles: ", triangles)
	_check(mesh.get_surface_count() == 1, "the core must be one surface (one draw call)")
	_check(triangles > 200 and triangles <= 2000, "triangle budget 200..2000, got %d" % triangles)
	_check(mesh.surface_get_material(0) is ShaderMaterial, "the core uses one ShaderMaterial")
	var size := mesh.get_aabb().size
	_check(size.x <= 1.3 and size.z <= 1.3 and size.y >= 0.7 and size.y <= 1.0, "gadget size is chunky but small: %s" % str(size))
	var arrays := mesh.surface_get_arrays(0)
	var vertex_count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for slot in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		_check((arrays[slot] as Array).size() == vertex_count, "vertex array %d has one entry per vertex" % slot)
	# No degenerate triangle and no NaN anywhere.
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bad := 0
	for i in range(0, positions.size(), 3):
		var area2 := (positions[i + 1] - positions[i]).cross(positions[i + 2] - positions[i]).length()
		if is_nan(area2) or area2 < 0.000001:
			bad += 1
	_check(bad == 0, "no degenerate triangles, found %d" % bad)
	# Godot front faces are clockwise: the stored (outward) normal must be opposite to (b-a)x(c-a), or the face is culled / lit inside out.
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var inside_out := 0
	for i in range(0, positions.size(), 3):
		var cross := (positions[i + 1] - positions[i]).cross(positions[i + 2] - positions[i])
		if cross.dot(normals[i]) > 0.0:
			inside_out += 1
	_check(inside_out == 0, "every triangle is wound clockwise around its outward normal, %d are not" % inside_out)
	# Emissive groups the shader reads must all exist: red, green, blue LED, screen backing and both digits' 14 cells.
	var groups := {}
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bits := {}
	for uv in uvs:
		groups[int(uv.x)] = true
		if int(uv.x) == 5:
			bits[int(uv.y)] = true
	for group in [1, 2, 3, 4, 5]:
		_check(groups.has(group), "emissive group %d is present" % group)
	_check(bits.size() == 14, "two digits x seven segments, got %d" % bits.size())
	_check(MODEL.SHADER.get_mode() == Shader.MODE_SPATIAL, "core shader is a spatial shader")
	var uniforms := []
	for entry in MODEL.SHADER.get_shader_uniform_list():
		uniforms.append(entry.name)
	for needed in ["leds", "segments_mask", "screen_glow"]:
		_check(needed in uniforms, "shader uniform %s exists" % needed)


func _snapshot(planted: bool, action: String, progress: float, fuse: float, result: String, site: String) -> Dictionary:
	return {"mode": "competitive", "bomb_planted": planted, "bomb_site": site, "bomb_fuse": fuse, "objective_action": action,
		"objective_progress": progress, "objective_result": result}


func _test_phase_mapping() -> void:
	_check(VISUAL.phase_of(_snapshot(false, "", 0.0, 0.0, "PLANT THE ENERGY CORE", "")) == VISUAL.PHASE_HIDDEN, "idle round shows nothing")
	_check(VISUAL.phase_of(_snapshot(false, "plant_b", 1.2, 0.0, "PLANT THE ENERGY CORE", "")) == VISUAL.PHASE_PLANTING, "plant_b is planting")
	_check(VISUAL.site_of(_snapshot(false, "plant_b", 1.2, 0.0, "", "")) == "B", "planting site comes from the action")
	_check(VISUAL.phase_of(_snapshot(true, "", 0.0, 30.0, "ENERGY CORE PLANTED • SITE A", "A")) == VISUAL.PHASE_ARMED, "planted is armed")
	_check(VISUAL.site_of(_snapshot(true, "", 0.0, 30.0, "", "A")) == "A", "planted site comes from bomb_site")
	_check(VISUAL.phase_of(_snapshot(true, "defuse", 1.0, 12.0, "", "A")) == VISUAL.PHASE_DEFUSING, "defuse action while planted is defusing")
	_check(VISUAL.phase_of(_snapshot(false, "", 0.0, 0.0, "ENERGY CORE DEFUSED", "A")) == VISUAL.PHASE_DEFUSED, "defused result keeps the defused core")
	_check(VISUAL.phase_of(_snapshot(false, "", 0.0, 0.0, "CORE DETONATED", "A")) == VISUAL.PHASE_HIDDEN, "a detonation hides the core (the explosion plays)")
	_check(VISUAL.phase_of(_snapshot(false, "", 0.0, 0.0, "PLANT THE ENERGY CORE", "A")) == VISUAL.PHASE_HIDDEN, "a new round hides it")
	_check(VISUAL.phase_of({}) == VISUAL.PHASE_HIDDEN, "an empty snapshot shows nothing")
	_check(VISUAL.site_of({}) == "", "an empty snapshot has no site")


func _test_screen_and_segments() -> void:
	_check(VISUAL.screen_text(VISUAL.PHASE_ARMED, 34.2) == "35", "the fuse is rounded up like the HUD: %s" % VISUAL.screen_text(VISUAL.PHASE_ARMED, 34.2))
	_check(VISUAL.screen_text(VISUAL.PHASE_ARMED, 0.0) == "00", "zero fuse shows 00")
	_check(VISUAL.screen_text(VISUAL.PHASE_ARMED, 120.0) == "99", "the screen has two digits")
	_check(VISUAL.screen_text(VISUAL.PHASE_PLANTING, 35.0) == "--", "planting shows dashes")
	_check(VISUAL.segments_mask("88") == 127 | (127 << 7), "88 lights all fourteen cells")
	_check(VISUAL.segments_mask("--") == 64 | (64 << 7), "dashes light only the middle bars")
	_check(VISUAL.segments_mask("10") == 6 | (63 << 7), "10 = b+c then a..f")
	# Every digit glyph differs and uses only bits 0..6.
	var seen := {}
	for glyph in "0123456789":
		var mask: int = VISUAL.GLYPHS[glyph]
		_check(mask > 0 and mask < 128, "glyph %s fits seven segments" % glyph)
		_check(not seen.has(mask), "glyph %s is unique" % glyph)
		seen[mask] = true


func _test_beat_and_rise() -> void:
	var previous := 0.0
	for fuse in [35.0, 30.0, 20.0, 10.0, 5.0, 2.0, 0.0]:
		var rate: float = VISUAL.beat_rate(fuse)
		_check(rate > previous, "the beat speeds up as the fuse burns down (fuse %.0f -> %.2f/s)" % [fuse, rate])
		previous = rate
	_check(VISUAL.beat_rate(35.0) < 1.5 and VISUAL.beat_rate(0.0) > 6.0, "beat range 1..8 per second")
	var last := -1.0
	for progress in [0.0, 0.5, 1.0, 2.0, 2.9, 3.0]:
		var rise: float = VISUAL.rise_of(VISUAL.PHASE_PLANTING, progress)
		_check(rise >= last, "the core rises monotonically with the plant progress")
		last = rise
	_check(is_equal_approx(VISUAL.rise_of(VISUAL.PHASE_PLANTING, 0.0), 0.0) and is_equal_approx(VISUAL.rise_of(VISUAL.PHASE_PLANTING, 3.0), 1.0), "rise runs 0..1 over the 3 s plant")
	_check(VISUAL.rise_of(VISUAL.PHASE_ARMED, 0.0) == 1.0, "an armed core is fully up")


func _test_poses() -> void:
	var planting: Dictionary = VISUAL.pose_for(VISUAL.PHASE_PLANTING, 35.0, 1.5, 0.0, 0.0)
	_check(is_equal_approx(float(planting.ring_fill), 0.5), "the ring fills with the plant progress")
	var armed_on: Dictionary = VISUAL.pose_for(VISUAL.PHASE_ARMED, 20.0, 0.0, 0.1, 0.0)
	var armed_off: Dictionary = VISUAL.pose_for(VISUAL.PHASE_ARMED, 20.0, 0.0, 0.6, 0.0)
	_check((armed_on.leds as Vector3).x > 0.9 and (armed_off.leds as Vector3).x < 0.2, "the red LED beats on and off")
	_check(int(armed_on.segments) == VISUAL.segments_mask("20"), "armed shows the fuse")
	var defusing: Dictionary = VISUAL.pose_for(VISUAL.PHASE_DEFUSING, 12.0, 1.5, 0.0, 0.0)
	_check(is_equal_approx((defusing.leds as Vector3).y, 0.5), "green LED fills with the defuse progress")
	_check(defusing.tint == VISUAL.COLOR_DEFUSING, "defusing is blue")
	var defused: Dictionary = VISUAL.pose_for(VISUAL.PHASE_DEFUSED, 0.0, 0.0, 0.0, 0.0)
	_check(defused.leds == Vector3(0.0, 1.0, 0.0), "defused is steady green")
	var hidden: Dictionary = VISUAL.pose_for(VISUAL.PHASE_HIDDEN, 0.0, 0.0, 0.0, 0.0)
	_check(float(hidden.glow) == 0.0 and float(hidden.beam) == 0.0 and (hidden.leds as Vector3) == Vector3.ZERO, "hidden has no glow or beam")
	_check(float(armed_on.beam) > float(armed_off.beam) and float(armed_off.beam) >= 0.4, "the light column pulses with the beat but never disappears while armed")
	_check(float(planting.beam) < float(armed_on.beam), "the column grows from the plant to the armed core")


func _count(node: Node, kind: String) -> int:
	var total := 0
	for child in node.get_children():
		match kind:
			"collision":
				total += 1 if (child is CollisionObject3D or child is CollisionShape3D) else 0
			"light":
				total += 1 if child is Light3D else 0
			"mesh":
				total += 1 if child is MeshInstance3D else 0
		total += _count(child, kind)
	return total


func _test_nodes() -> void:
	var desktop := VISUAL.new()
	desktop.setup("A", true)
	root.add_child(desktop)
	var phone := VISUAL.new()
	phone.setup("B", false)
	root.add_child(phone)
	_check(_count(desktop, "collision") == 0 and _count(phone, "collision") == 0, "the core has no collision (map collision hash must not change)")
	_check(_count(phone, "light") == 0, "no dynamic light on phones")
	_check(_count(desktop, "light") == 1, "desktop has one soft light")
	_check(_count(phone, "mesh") == 4, "model + glow + ring + beam: four draw calls")
	_check(not desktop.visible and desktop.phase == VISUAL.PHASE_HIDDEN, "starts hidden")
	_check(desktop.apply_state(_snapshot(true, "", 0.0, 35.0, "", "A")) and desktop.visible, "an armed snapshot shows it")
	_check(not desktop.apply_state(_snapshot(false, "", 0.0, 0.0, "CORE DETONATED", "A")) and not desktop.visible, "a detonation hides it")
	desktop.free()
	phone.free()


## Two clients receiving the same snapshots end in the same look (the state lives on the server).
func _test_clients_agree() -> void:
	var first := VISUAL.new()
	first.setup("A", false)
	root.add_child(first)
	var second := VISUAL.new()
	second.setup("A", false)
	root.add_child(second)
	var timeline := [
		_snapshot(false, "plant_a", 0.5, 0.0, "", ""), _snapshot(false, "plant_a", 2.0, 0.0, "", ""),
		_snapshot(true, "", 0.0, 35.0, "ENERGY CORE PLANTED • SITE A", "A"), _snapshot(true, "", 0.0, 30.0, "", "A"),
		_snapshot(true, "defuse", 1.5, 10.0, "", "A"), _snapshot(false, "", 0.0, 0.0, "ENERGY CORE DEFUSED", "A"),
	]
	for snapshot in timeline:
		first.apply_state(snapshot)
		second.apply_state(snapshot)
		first.advance(0.05)
		second.advance(0.05)
		_check(first.phase == second.phase, "both clients are in phase %s" % first.phase)
		var a: Dictionary = VISUAL.pose_for(first.phase, first._fuse, first._progress, first._beat, first._time)
		var b: Dictionary = VISUAL.pose_for(second.phase, second._fuse, second._progress, second._beat, second._time)
		_check(str(a) == str(b), "both clients show the same pose in %s" % first.phase)
	_check(first.phase == VISUAL.PHASE_DEFUSED, "the timeline ends defused")
	# The local fuse tracks the server value and never runs away from it.
	first.apply_state(_snapshot(true, "", 0.0, 20.0, "", "A"))
	for _i in range(40):
		first.advance(0.05)
	_check(absf(first._fuse - 18.0) < 0.01, "between snapshots the fuse counts down locally (%.2f)" % first._fuse)
	first.apply_state(_snapshot(true, "", 0.0, 18.05, "", "A"))
	_check(absf(first._fuse - 18.0) < 0.01, "a close snapshot does not make the digits jump")
	first.apply_state(_snapshot(true, "", 0.0, 9.0, "", "A"))
	_check(absf(first._fuse - 9.0) < 0.01, "a far snapshot re-syncs the fuse")
	first.free()
	second.free()
