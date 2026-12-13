extends SceneTree
## The tournament town's own assets: the synthesized sounds, the ox model and heraldic crest, and the stampede's
## client picture (it has to put every ox exactly where the shared timeline says, and clean up after itself).
const AUDIO := preload("res://scripts/ox/ox_audio.gd")
const MODEL := preload("res://scripts/ox/ox_model.gd")
const OX := preload("res://scripts/ox/ox_stampede.gd")
const FX := preload("res://scripts/ox/ox_stampede_fx.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)


func _run() -> void:
	_audio()
	_model()
	await _fx()
	if failures == 0:
		print("PASS: ox assets (audio, model, crest, stampede picture)")
	quit(1 if failures > 0 else 0)


func _peak_and_energy(wav: AudioStreamWAV) -> Array:
	var data := wav.data
	var peak := 0.0
	var energy := 0.0
	var count := data.size() / 2
	for index in range(count):
		var value := absf(float(data.decode_s16(index * 2)) / 32768.0)
		peak = maxf(peak, value)
		energy += value * value
	return [peak, sqrt(energy / float(maxi(1, count)))]


func _audio() -> void:
	var seen := {}
	for id: String in AUDIO.IDS:
		var wav := AUDIO.stream(id)
		_check(wav != null and wav.data.size() > 0, "%s has samples" % id)
		_check(AUDIO.stream(id) == wav, "%s is cached" % id)
		var seconds := AUDIO.seconds(wav)
		_check(seconds > 0.4 and seconds < 4.0, "%s length is sane (%.2f s)" % [id, seconds])
		var stats := _peak_and_energy(wav)
		_check(stats[0] > 0.6 and stats[0] <= 0.99, "%s is normalised, not clipped (peak %.2f)" % [id, stats[0]])
		_check(stats[1] > 0.02, "%s is not near-silent (rms %.3f)" % [id, stats[1]])
		seen[hash(wav.data)] = id
	_check(seen.size() == AUDIO.IDS.size(), "every sound is different from the others")
	var hooves := AUDIO.stream("hoof_beat")
	_check(hooves.loop_mode == AudioStreamWAV.LOOP_FORWARD and hooves.loop_end == hooves.data.size() / 2, "the hoofbeat loops over its whole length")
	# A loop without a click: the first and last samples are both close to silence.
	_check(absf(float(hooves.data.decode_s16(0))) < 2500.0 and absf(float(hooves.data.decode_s16(hooves.data.size() - 2))) < 2500.0, "the hoofbeat loop seam is quiet")
	_check(AUDIO.stream("bell_toll").loop_mode == AudioStreamWAV.LOOP_DISABLED, "the bell rings once")
	_check(AUDIO.seconds(AUDIO.stream("bell_toll")) > AUDIO.seconds(AUDIO.stream("ox_horn")), "the bell rings out longer than the horn")


func _triangles(node: Node) -> int:
	var total := 0
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for child in meshes:
		var mesh: Mesh = child.mesh
		for surface in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			total += (indices.size() if indices.size() > 0 else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return total


func _model() -> void:
	var ox := MODEL.build()
	var legs: Array = ox.get_meta("legs")
	_check(legs.size() == 4, "four legs")
	for index in range(4):
		_check(legs[index].name == MODEL.LEG_NAMES[index], "leg %d is %s" % [index, MODEL.LEG_NAMES[index]])
	var triangles := _triangles(ox)
	_check(triangles > 300 and triangles < 2500, "the ox stays low-poly (%d triangles)" % triangles)
	var meshes := ox.find_children("*", "MeshInstance3D", true, false)
	# Body + four legs + tail: six draw calls at most, so five oxen are cheap.
	_check(meshes.size() <= 8, "few draw calls per ox (%d)" % meshes.size())
	# Gallop moves the legs, standing does not, and the legs of one pair are not in lock-step.
	MODEL.animate(ox, 1.0, 0.0)
	var standing: float = absf(legs[0].rotation.x) + absf(legs[2].rotation.x)
	MODEL.animate(ox, 1.0, 1.0)
	var galloping: float = absf(legs[0].rotation.x) + absf(legs[2].rotation.x)
	_check(standing < 0.0001 and galloping > 0.3, "standing is still, gallop swings the legs (%.3f / %.3f)" % [standing, galloping])
	_check(not is_equal_approx(legs[0].rotation.x, legs[2].rotation.x), "front and rear legs strike at different times")
	# Colour comes from the vertex colours, so different coats share one material.
	var brown := MODEL.build(MODEL.COATS[0])
	var cream := MODEL.build(MODEL.COATS[2])
	_check(brown.get_meta("body").mesh != cream.get_meta("body").mesh, "each coat has its own mesh")
	_check((brown.get_meta("body") as MeshInstance3D).get_surface_override_material(0) == null and MODEL.material() != null, "one shared material")
	var crest := MODEL.crest(1.0)
	_check(crest.mesh != null and _triangles(crest) > 20, "the crest has geometry")
	var sized := MODEL.build()
	var aabb := (sized.get_meta("body") as MeshInstance3D).get_aabb()
	sized.free()
	_check(aabb.size.z > 2.4 and aabb.size.y > 1.4 and aabb.size.y < 2.4, "an ox is body-sized (%s)" % str(aabb.size))
	for node in [ox, brown, cream, crest]:
		node.free()


func _fx() -> void:
	var fx := FX.new()
	root.add_child(fx)
	await process_frame
	for variant in range(OX.variant_count()):
		fx.sync_state({"kind": "stampede", "serial": variant + 1, "variant": variant, "elapsed": 0.0})
		_check(fx.get_node("LaneMarking") != null, "variant %d draws its lane" % variant)
		var rect := OX.lane_rect(variant)
		var lane: MeshInstance3D = fx.get_node("LaneMarking")
		_check(absf(lane.position.x - rect.get_center().x) < 0.001 and absf(lane.position.z - rect.get_center().y) < 0.001, "variant %d lane marking sits on the route" % variant)
		fx.apply_time(1.5)
		_check(lane.visible, "variant %d lane is marked during the warning" % variant)
		var shown := 0
		for index in range(OX.ox_count()):
			shown += 1 if fx.get_node("Ox%d" % index).visible else 0
		_check(shown == 0, "variant %d: no ox before the run (warning)" % variant)
		for t in [OX.WARNING + 0.4, OX.WARNING + 2.0, OX.WARNING + 3.4]:
			fx.apply_time(t)
			for index in range(OX.ox_count()):
				var expected := OX.ox_state(variant, index, t)
				var ox: Node3D = fx.get_node("Ox%d" % index)
				if expected.is_empty():
					_check(not ox.visible, "variant %d ox %d hidden at %.1f" % [variant, index, t])
				else:
					var at: Vector3 = expected[0]
					_check(ox.visible and ox.position.distance_to(at) < 0.001, "variant %d ox %d is where the timeline puts it at %.1f s" % [variant, index, t])
					# The model faces -Z; the herd running toward +Z is turned round.
					var facing := -ox.global_transform.basis.z.normalized()
					_check(facing.dot(expected[1]) > 0.99, "variant %d ox %d faces its direction of travel" % [variant, index])
		_check(fx.nearest_ox_distance(Vector3(OX.LANES[OX.lane_index(variant)].x, 0.0, 0.0)) < 40.0, "variant %d reports a distance while running" % variant)
		fx.apply_time(OX.total_time() + 0.1)
		_check(not lane.visible and fx.nearest_ox_distance(Vector3.ZERO) == INF, "variant %d is gone after the stampede" % variant)
	# A newer stampede replaces the old picture instead of piling up.
	var before := fx.get_child_count()
	fx.sync_state({"kind": "stampede", "serial": 99, "variant": 1, "elapsed": 0.0})
	await process_frame
	var oxen := fx.find_children("Ox*", "Node3D", false, false)
	_check(oxen.size() == OX.ox_count(), "a new stampede has exactly %d oxen (%d)" % [OX.ox_count(), oxen.size()])
	# Clock sync: a big drift snaps, a small one eases.
	fx.sync_state({"kind": "stampede", "serial": 99, "variant": 1, "elapsed": 5.0})
	_check(is_equal_approx(fx.time, 5.0), "a big clock drift snaps to the server")
	fx.sync_state({"kind": "stampede", "serial": 99, "variant": 1, "elapsed": 5.1})
	_check(fx.time > 5.0 and fx.time < 5.1, "a small drift is eased (%.3f)" % fx.time)
	fx.queue_free()
	await process_frame
