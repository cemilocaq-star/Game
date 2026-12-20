extends Node3D
## IP-6: the sound and the spray of the Citadel's water, client side only.
##
## * Positional sound: a seamless water loop made in code (no audio files, nothing to license) plays from the fountain, the canal weir and two
##   stretches of canal. At most `voices` of them play at once (the nearest ones inside `HEARING_RANGE`); each one is run through the game's own
##   sound-path model (sound_paths.gd): behind a wall it is muffled, round a corner it comes from the opening. Sources out of range are stopped.
## * Splash spray: a POOL of CPUParticles3D (`systems` of them, `amount` particles each) is handed to the nearest spray sources, so the number
##   of particle systems and particles is the same wherever the player stands and never grows with the number of sources.
## Both limits come from the quality tier (GraphicsManager.settings_for: water_voices, splash_systems, splash_amount). Nothing here touches
## collision, gameplay or the network.

const PATHS := preload("res://scripts/sound_paths.gd")
const BUSES := preload("res://scripts/audio_buses.gd")
const WORLD_AUDIO := preload("res://scripts/world_audio.gd")

const NODE_NAME := "WaterEffects"
const HEARING_RANGE := 30.0
const SPRAY_RANGE := 34.0
const UPDATE_SECONDS := 0.25
const SAMPLE_RATE := 22050
const LOOP_SECONDS := 2.0
## kind -> {db (volume at the source), cutoff (low-pass of the noise, Hz), rumble (low-frequency throb 0..1)}
const VOICES := {
	"fountain": {"db": -8.0, "cutoff": 5200.0, "rumble": 0.25, "unit": 5.0},
	"weir": {"db": -6.0, "cutoff": 3000.0, "rumble": 0.5, "unit": 7.0},
	"canal": {"db": -15.0, "cutoff": 900.0, "rumble": 0.35, "unit": 9.0},
}
const SPRAY := {
	"fountain": {"ring": 1.0, "velocity": Vector2(2.4, 4.0), "spread": 32.0, "size": 0.2},
	"weir": {"box": Vector3(0.35, 0.05, 2.2), "velocity": Vector2(1.6, 3.0), "spread": 38.0, "size": 0.2},
}

static var _streams: Dictionary = {}

## Per tier, set by configure(): how many voices, how many spray systems, particles per system.
var voices := 2
var systems := 1
var amount := 10
## [{"kind": String, "position": Vector3, "voice": bool, "spray": bool}], in world space.
var sources: Array[Dictionary] = []
var _players: Array[AudioStreamPlayer3D] = []
var _pool: Array[CPUParticles3D] = []
var _assigned: Dictionary = {}  # pool index -> source index
var _timer := 0.0


## Builds the node under `map_root` (once) for the water that exists there. `limits` is GraphicsManager.settings().
static func attach(map_root: Node3D, limits: Dictionary) -> Node3D:
	var existing := map_root.get_node_or_null(NODE_NAME)
	if existing != null:
		existing.configure(limits)
		return existing
	var node: Node3D = (load("res://scripts/maps/water_effects.gd") as GDScript).new()
	node.name = NODE_NAME
	var found: Array[Dictionary] = []
	if map_root.get_node_or_null("WaterVisuals/FountainCascade") != null:
		found.append({"kind": "fountain", "position": Vector3(0.0, 1.2, 0.0), "voice": true, "spray": true})
	var weir := map_root.get_node_or_null("WaterVisuals/WeirOverflow")
	if weir != null:
		var crest := weir.get_node_or_null("Crest") as Node3D
		var at: Vector3 = crest.position if crest != null else Vector3(0.0, -1.4, -39.5)
		found.append({"kind": "weir", "position": at + Vector3(0.55, -0.3, 0.0), "voice": true, "spray": true})
		for x in [-42.0, 42.0]:
			found.append({"kind": "canal", "position": Vector3(x, -1.2, at.z), "voice": true, "spray": false})
	node.sources = found
	map_root.add_child(node)
	node.configure(limits)
	return node


func configure(limits: Dictionary) -> void:
	voices = int(limits.get("water_voices", 2))
	systems = int(limits.get("splash_systems", 1))
	amount = int(limits.get("splash_amount", 10))
	_build_voices()
	_build_pool()


func _build_voices() -> void:
	for player in _players:
		remove_child(player)
		player.queue_free()
	_players.clear()
	for index in range(sources.size()):
		var spec: Dictionary = VOICES[sources[index].kind]
		var player := AudioStreamPlayer3D.new()
		player.name = "WaterVoice%d" % index
		player.stream = stream(sources[index].kind)
		player.max_distance = HEARING_RANGE
		player.unit_size = float(spec.unit)
		player.volume_db = float(spec.db)
		player.bus = BUSES.bus_or_master(BUSES.SFX)
		player.autoplay = false
		add_child(player)
		player.position = sources[index].position
		_players.append(player)


func _build_pool() -> void:
	for system in _pool:
		remove_child(system)
		system.queue_free()
	_pool.clear()
	_assigned.clear()
	for index in range(systems):
		var system := CPUParticles3D.new()
		system.name = "Splash%d" % index
		system.emitting = false
		system.visible = false
		system.amount = maxi(amount, 1)
		system.lifetime = 0.8
		system.local_coords = false
		system.fixed_fps = 30
		system.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		system.visibility_range_end = SPRAY_RANGE + 6.0
		system.gravity = Vector3(0.0, -9.8, 0.0)
		system.direction = Vector3.UP
		system.randomness = 1.0
		system.scale_amount_min = 0.6
		system.scale_amount_max = 1.2
		var quad := QuadMesh.new()
		quad.size = Vector2(0.24, 0.24)
		var material := StandardMaterial3D.new()
		material.albedo_texture = droplet_texture()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.vertex_color_use_as_albedo = true
		material.albedo_color = Color(1.0, 1.0, 1.0)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		quad.material = material
		system.mesh = quad
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 1.0))
		fade.set_color(1, Color(1, 1, 1, 0.0))
		system.color_ramp = fade
		add_child(system)
		_pool.append(system)


static var _droplet: GradientTexture2D


## Round soft droplet sprite (white, alpha falls off from the middle): spray reads as drops and mist, not as square chips.
static func droplet_texture() -> GradientTexture2D:
	if _droplet == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.0)])
		_droplet = GradientTexture2D.new()
		_droplet.gradient = gradient
		_droplet.fill = GradientTexture2D.FILL_RADIAL
		_droplet.fill_from = Vector2(0.5, 0.5)
		_droplet.fill_to = Vector2(1.0, 0.5)
		_droplet.width = 32
		_droplet.height = 32
	return _droplet


func _process(delta: float) -> void:
	_timer += delta
	if _timer < UPDATE_SECONDS:
		return
	_timer = 0.0
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	var tracer: Callable = PATHS.physics_tracer(get_world_3d().direct_space_state, WORLD_AUDIO.listener_exclusions(self))
	update_now(camera.global_position, tracer)


## One update step for a listener at `listener`: picks the nearest voices and spray sources and applies the sound paths. Public for tests.
func update_now(listener: Vector3, tracer: Callable) -> void:
	var by_distance: Array = []
	for index in range(sources.size()):
		by_distance.append([listener.distance_to(sources[index].position), index])
	by_distance.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var playing := 0
	for entry: Array in by_distance:
		var index: int = entry[1]
		var player := _players[index] if index < _players.size() else null
		if player == null:
			continue
		var audible: bool = sources[index].voice and entry[0] <= HEARING_RANGE and playing < voices
		if audible:
			playing += 1
			var spec: Dictionary = VOICES[sources[index].kind]
			var resolved: Dictionary = PATHS.resolve(listener, sources[index].position, tracer)
			PATHS.apply(player, resolved, sources[index].position, float(spec.db))
			player.set_meta("sound_path", resolved.kind)
			if not player.playing:
				player.play(randf() * LOOP_SECONDS)
		elif player.playing:
			player.stop()
	# Spray: the pool goes to the nearest spray sources.
	var wanted: Array[int] = []
	for entry: Array in by_distance:
		var index: int = entry[1]
		if sources[index].spray and entry[0] <= SPRAY_RANGE and wanted.size() < _pool.size():
			wanted.append(index)
	var keep: Dictionary = {}
	for slot in _assigned:
		if wanted.has(_assigned[slot]):
			keep[_assigned[slot]] = slot
	var free_slots: Array[int] = []
	for slot in range(_pool.size()):
		if not (_assigned.has(slot) and keep.has(_assigned[slot])):
			free_slots.append(slot)
	var next_assigned: Dictionary = {}
	for index in wanted:
		var slot: int = keep.get(index, -1)
		if slot < 0:
			slot = free_slots.pop_front()
			_aim(_pool[slot], sources[index])
		next_assigned[slot] = index
	_assigned = next_assigned
	for slot in range(_pool.size()):
		var active := _assigned.has(slot)
		_pool[slot].visible = active
		_pool[slot].emitting = active


func _aim(system: CPUParticles3D, source: Dictionary) -> void:
	if not SPRAY.has(source.kind):
		return
	var spec: Dictionary = SPRAY[source.kind]
	system.global_position = source.position
	system.initial_velocity_min = float((spec.velocity as Vector2).x)
	system.initial_velocity_max = float((spec.velocity as Vector2).y)
	system.spread = float(spec.spread)
	system.mesh.size = Vector2(float(spec.size), float(spec.size))
	if spec.has("ring"):
		system.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		system.emission_ring_axis = Vector3.UP
		system.emission_ring_height = 0.05
		system.emission_ring_radius = float(spec.ring)
		system.emission_ring_inner_radius = float(spec.ring) * 0.85
	else:
		system.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		system.emission_box_extents = spec.box
	system.restart()


## Number of sources a spray system is serving right now (tests).
func spray_assignments() -> Dictionary:
	return _assigned.duplicate()


## Seamless, deterministic water loop of a kind, built once: low-passed noise with a slow throb whose cycles fit the loop exactly.
static func stream(kind: String) -> AudioStreamWAV:
	if _streams.has(kind):
		return _streams[kind]
	var spec: Dictionary = VOICES[kind]
	var count := int(SAMPLE_RATE * LOOP_SECONDS)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("water_" + kind)
	var noise := PackedFloat32Array()
	noise.resize(count)
	for i in range(count):
		noise[i] = rng.randf() * 2.0 - 1.0
	# One-pole low-pass, run around the loop twice so the end flows into the start; the second pass is kept.
	var alpha := 1.0 - exp(-TAU * float(spec.cutoff) / float(SAMPLE_RATE))
	var state := 0.0
	var filtered := PackedFloat32Array()
	filtered.resize(count)
	for pass_index in range(2):
		for i in range(count):
			state += alpha * (noise[i] - state)
			filtered[i] = state
	# Remove the slow drift (high-pass by subtracting a long moving average would be costly; a second one-pole on the same pass is enough).
	var slow := 0.0
	var slow_alpha := 1.0 - exp(-TAU * 60.0 / float(SAMPLE_RATE))
	for pass_index in range(2):
		for i in range(count):
			slow += slow_alpha * (filtered[i] - slow)
			if pass_index == 1:
				filtered[i] -= slow
	var peak := 0.0001
	for i in range(count):
		peak = maxf(peak, absf(filtered[i]))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(count)
		# 2, 3 and 5 whole cycles per loop: the envelope is identical at both ends.
		var throb := 1.0 - float(spec.rumble) * (0.5 + 0.25 * sin(TAU * 2.0 * t) + 0.15 * sin(TAU * 3.0 * t + 1.0) + 0.1 * sin(TAU * 5.0 * t + 2.0))
		var sample := clampf(filtered[i] / peak * throb * 0.8, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	_streams[kind] = wav
	return wav
