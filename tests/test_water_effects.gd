extends SceneTree
## IP-6: water sound and pooled spray. Checks: loops are seamless, not silent and differ by kind; the real Citadel gets 4 voices
## (fountain, weir, two canal stretches) and 2 spray sources; per-tier limits hold wherever the listener stands (voices playing,
## spray systems, particles); out-of-range sources are silent; a wall muffles a voice (sound path); reconfiguring to a lower tier
## shrinks the pool; the effects add no collision, light or body.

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


func _clear_tracer(_from: Vector3, _to: Vector3) -> Dictionary:
	return {}


func _count(node: Node, cls: String) -> int:
	return node.find_children("*", cls, true, false).size()


func _playing(effects: Node3D) -> int:
	var total := 0
	for child in effects.get_children():
		if child is AudioStreamPlayer3D and (child as AudioStreamPlayer3D).playing:
			total += 1
	return total


func _emitting(effects: Node3D) -> int:
	var total := 0
	for child in effects.get_children():
		if child is CPUParticles3D and (child as CPUParticles3D).emitting:
			total += 1
	return total


func _samples(wav: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in range(wav.data.size() / 2):
		out.append(float(wav.data.decode_s16(i * 2)) / 32768.0)
	return out


func _rms(values: PackedFloat32Array) -> float:
	var sum := 0.0
	for v in values:
		sum += v * v
	return sqrt(sum / maxf(1.0, float(values.size())))


func _zero_crossings(values: PackedFloat32Array) -> float:
	var count := 0
	for i in range(1, values.size()):
		if (values[i - 1] < 0.0) != (values[i] < 0.0):
			count += 1
	return float(count) / float(values.size())


func _run() -> void:
	# --- streams
	var rates := {}
	for kind in FX.VOICES:
		var wav: AudioStreamWAV = FX.stream(kind)
		var samples := _samples(wav)
		_check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end == samples.size(), kind + ": loops the whole stream")
		_check(samples.size() == int(FX.SAMPLE_RATE * FX.LOOP_SECONDS), kind + ": length")
		var level := _rms(samples)
		_check(level > 0.03 and level < 0.7, "%s: audible but not clipped (rms %.3f)" % [kind, level])
		var step := 0.0
		for i in range(1, 200):
			step = maxf(step, absf(samples[i] - samples[i - 1]))
		var seam := absf(samples[0] - samples[samples.size() - 1])
		_check(seam < maxf(step * 4.0, 0.05), "%s: loop seam %.4f is as smooth as the signal (max step %.4f)" % [kind, seam, step])
		rates[kind] = _zero_crossings(samples)
		_check(FX.stream(kind) == wav, kind + ": cached")
	_check(rates.fountain > rates.weir and rates.weir > rates.canal, "brightness order fountain > weir > canal (zero crossings %s)" % str(rates))

	# --- tier limits
	var tiers := {}
	for quality in ["LOW", "MEDIUM", "HIGH"]:
		for touch in [true, false]:
			var setting: Dictionary = GRAPHICS.settings_for(quality, touch)
			tiers[quality + str(touch)] = setting
			_check(int(setting.water_voices) >= 1 and int(setting.splash_systems) >= 1 and int(setting.splash_amount) >= 4, quality + ": limits present")
	_check(int(tiers["LOWtrue"].splash_systems) * int(tiers["LOWtrue"].splash_amount) <= 8, "Mobile-Low: at most 8 spray particles in total")
	_check(int(tiers["MEDIUMtrue"].splash_systems) * int(tiers["MEDIUMtrue"].splash_amount) <= 24, "Mobile-Mid: at most 24 spray particles in total")
	_check(int(tiers["LOWtrue"].water_voices) <= int(tiers["MEDIUMtrue"].water_voices) and int(tiers["MEDIUMtrue"].water_voices) <= int(tiers["HIGHfalse"].water_voices), "voices grow with the tier")

	# --- real Citadel
	var holder := Node3D.new()
	root.add_child(holder)
	var world: Node3D = MAP_WORLD.build(holder, 0)
	WATER.apply(world, false)
	var shapes := _count(world, "CollisionShape3D")
	var effects: Node3D = FX.attach(world, tiers["MEDIUMfalse"])
	_check(world.get_node_or_null(FX.NODE_NAME) == effects, "node attached under the map")
	_check(FX.attach(world, tiers["MEDIUMfalse"]) == effects and world.get_children().filter(func(n): return n.name == FX.NODE_NAME).size() == 1, "attach is idempotent")
	var kinds: Array[String] = []
	for source in effects.sources:
		kinds.append(source.kind)
	kinds.sort()
	_check(kinds == ["canal", "canal", "fountain", "weir"], "Citadel sources: fountain, weir, two canal stretches (got %s)" % str(kinds))
	var spray_sources := 0
	for source in effects.sources:
		if source.spray:
			spray_sources += 1
	_check(spray_sources == 2, "two spray sources")
	_check(_count(effects, "CollisionObject3D") == 0 and _count(effects, "Light3D") == 0 and _count(world, "CollisionShape3D") == shapes, "no collision, body or light added")

	# standing at the fountain: only sources in range sound, within the voice cap; the pool never exceeds its size
	var at_fountain := Vector3(3.0, 1.7, 3.0)
	effects.update_now(at_fountain, _clear_tracer)
	_check(_playing(effects) >= 1 and _playing(effects) <= int(tiers["MEDIUMfalse"].water_voices), "MEDIUM at the fountain: 1..%d voices (got %d)" % [int(tiers["MEDIUMfalse"].water_voices), _playing(effects)])
	_check(_emitting(effects) == 1, "only the fountain is in spray range (got %d systems)" % _emitting(effects))
	var fountain_slot: Dictionary = effects.spray_assignments()
	_check(fountain_slot.size() == 1, "one spray assignment")
	# far from everything: silence and no spray
	effects.update_now(Vector3(0.0, 1.7, 40.0), _clear_tracer)
	_check(_playing(effects) == 0 and _emitting(effects) == 0, "out of range: silent, no spray (voices %d, spray %d)" % [_playing(effects), _emitting(effects)])
	for child in effects.get_children():
		if child is CPUParticles3D:
			_check(not (child as CPUParticles3D).visible or (child as CPUParticles3D).emitting, "idle spray system is hidden")
	# between the fountain and the weir: both spray, pool of 2 is full
	effects.update_now(Vector3(0.5, 1.7, -22.0), _clear_tracer)
	var pool_size := 0
	for child in effects.get_children():
		if child is CPUParticles3D:
			pool_size += 1
			_check((child as CPUParticles3D).amount <= int(tiers["MEDIUMfalse"].splash_amount), "particles per system within the tier limit")
	_check(pool_size == int(tiers["MEDIUMfalse"].splash_systems), "pool size follows the tier (%d)" % pool_size)
	_check(_emitting(effects) <= pool_size, "never more spray systems than the pool")
	# at the weir the nearest spray source is the weir, and the weir voice plays
	effects.update_now(Vector3(2.0, 1.7, -36.0), _clear_tracer)
	var weir_kind := ""
	for slot in effects.spray_assignments():
		weir_kind = effects.sources[effects.spray_assignments()[slot]].kind
	_check(weir_kind == "weir" or _emitting(effects) == 2, "weir spray assigned near the weir")
	_check(_playing(effects) <= int(tiers["MEDIUMfalse"].water_voices), "voice cap holds at the weir")

	# the voice cap is a real limit: five sources in earshot, a tier that allows two
	var crowded: Node3D = FX.attach(world, tiers["LOWtrue"])
	var original: Array[Dictionary] = crowded.sources.duplicate()
	var fake: Array[Dictionary] = []
	for i in range(5):
		fake.append({"kind": "fountain" if i < 4 else "canal", "position": Vector3(float(i), 0.0, 0.0), "voice": true, "spray": i < 4})
	crowded.sources = fake
	crowded.configure(tiers["LOWtrue"])
	crowded.update_now(Vector3(2.0, 1.7, 2.0), _clear_tracer)
	_check(_playing(crowded) == int(tiers["LOWtrue"].water_voices), "five sources in earshot: exactly the tier's %d voices play (got %d)" % [int(tiers["LOWtrue"].water_voices), _playing(crowded)])
	_check(_emitting(crowded) == int(tiers["LOWtrue"].splash_systems), "four spray sources: exactly the tier's %d systems emit (got %d)" % [int(tiers["LOWtrue"].splash_systems), _emitting(crowded)])
	var nearest_playing := false
	for child in crowded.get_children():
		if child.name == "WaterVoice2":
			nearest_playing = (child as AudioStreamPlayer3D).playing
	_check(nearest_playing, "the voice nearest to the listener is one of those that play")
	crowded.sources = original
	crowded.configure(tiers["MEDIUMfalse"])

	# a wall between ear and source muffles the voice (sound path)
	var wall_tracer := func(from: Vector3, to: Vector3) -> Dictionary:
		# a thin wall at x = 1.5 between the listener (x = 5) and the fountain (x = 0)
		if (from.x - 1.5) * (to.x - 1.5) < 0.0:
			return {"position": Vector3(1.5, from.y, from.z)}
		return {}
	effects.update_now(Vector3(5.0, 1.7, 0.0), _clear_tracer)
	var clear_cutoff := 0.0
	for child in effects.get_children():
		if child.name == "WaterVoice0":
			clear_cutoff = (child as AudioStreamPlayer3D).attenuation_filter_cutoff_hz
	_check(clear_cutoff >= 20000.0, "clear line: full-bandwidth voice (cutoff %.0f)" % clear_cutoff)
	effects.update_now(Vector3(5.0, 1.7, 0.0), wall_tracer)
	var muffled_cutoff := 99999.0
	var muffled_db := 0.0
	for child in effects.get_children():
		if child.name == "WaterVoice0":
			muffled_cutoff = (child as AudioStreamPlayer3D).attenuation_filter_cutoff_hz
			muffled_db = (child as AudioStreamPlayer3D).volume_db
	_check(muffled_cutoff < 10000.0, "a wall makes the fountain voice duller (cutoff %.0f)" % muffled_cutoff)
	_check(muffled_db < float(FX.VOICES.fountain.db) - 3.0, "and quieter (%.1f dB vs %.1f)" % [muffled_db, float(FX.VOICES.fountain.db)])

	# lowering the tier shrinks the pool and the voice cap
	effects.configure(tiers["LOWtrue"])
	effects.update_now(Vector3(0.5, 1.7, -22.0), _clear_tracer)
	pool_size = 0
	for child in effects.get_children():
		if child is CPUParticles3D:
			pool_size += 1
	_check(pool_size == 1 and _emitting(effects) <= 1, "Mobile-Low: one spray system (got %d)" % pool_size)
	_check(_playing(effects) <= 2, "Mobile-Low: at most two voices (got %d)" % _playing(effects))
	effects.configure(tiers["HIGHfalse"])
	effects.update_now(at_fountain, _clear_tracer)
	_check(_playing(effects) <= 4 and _playing(effects) >= 1, "Desktop-High voices within cap")

	# no water -> nothing to attach to
	var empty := Node3D.new()
	root.add_child(empty)
	var none: Node3D = FX.attach(empty, tiers["LOWtrue"])
	_check(none.sources.is_empty() and _count(none, "CPUParticles3D") == 1 and _playing(none) == 0, "a map without water makes no voices")

	print("WATER EFFECTS TEST %s (%d failures)" % ["PASS" if failures.is_empty() else "FAIL", failures.size()])
	for failure in failures:
		print("  FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
