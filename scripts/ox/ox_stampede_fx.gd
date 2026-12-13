extends Node3D
## Client-only picture of the OX STAMPEDE. It owns no gameplay: the server decides who is trampled from the same pure
## timeline (ox_stampede.gd), this node only draws that timeline - the lane marking during the warning, the herd while
## it runs, dust and sound. The room snapshot supplies `variant`, `serial` and `elapsed`.

const OX := preload("res://scripts/ox/ox_stampede.gd")
const MODEL := preload("res://scripts/ox/ox_model.gd")
const AUDIO := preload("res://scripts/ox/ox_audio.gd")
const AUDIO_BUSES := preload("res://scripts/audio_buses.gd")

## Gallop phase advances by this many radians per metre travelled (one stride is about 4 m at a gallop).
const PHASE_PER_METRE := 1.55
## Drift between the local clock and the server clock that is corrected at once; smaller drift is eased out.
const SNAP_DRIFT := 0.25

var variant := -1
var serial := -1
var time := -1.0

var _oxen: Array[Node3D] = []
var _dust: Array[CPUParticles3D] = []
var _lane: MeshInstance3D
var _lane_material: ShaderMaterial
var _horn := AudioStreamPlayer3D.new()
var _hooves := AudioStreamPlayer3D.new()
var _horn_played := false


## The lane marking: a tinted strip with chevrons that run in the direction of the herd, pulsing faster the closer the
## herd is. Unshaded, so it is visible in the dusk lighting and costs one draw call.
const LANE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float scroll = 0.0;
uniform float direction = 1.0;
uniform float urgency = 0.0;
uniform float length_m = 41.0;
uniform vec4 tint : source_color = vec4(0.95, 0.62, 0.12, 1.0);
void fragment() {
	// UV.y runs along the lane, UV.x across it.
	float along = UV.y * length_m;
	float chevron = abs(UV.x - 0.5) * 2.0;
	float band = fract((along * direction - scroll) / 3.0 + chevron * 0.35);
	float stripe = smoothstep(0.0, 0.08, band) * (1.0 - smoothstep(0.38, 0.46, band));
	float edge = smoothstep(0.86, 0.94, chevron);
	float pulse = 0.5 + 0.5 * sin(TIME * (5.0 + 9.0 * urgency));
	float alpha = (stripe * 0.5 + edge * 0.75) * (0.55 + 0.45 * pulse);
	ALBEDO = tint.rgb;
	ALPHA = alpha * tint.a;
}
"""


func _ready() -> void:
	name = "OxStampedeFx"
	_horn.stream = AUDIO.stream("ox_horn")
	_horn.max_distance = 140.0
	_horn.unit_size = 40.0
	_horn.volume_db = -3.0
	_horn.bus = AUDIO_BUSES.bus_or_master(AUDIO_BUSES.EVENTS)
	add_child(_horn)
	_hooves.stream = AUDIO.stream("hoof_beat")
	_hooves.max_distance = 70.0
	_hooves.unit_size = 10.0
	_hooves.volume_db = -4.0
	_hooves.bus = AUDIO_BUSES.bus_or_master(AUDIO_BUSES.EVENTS)
	add_child(_hooves)


## Apply the `meme` dictionary of a room snapshot ({"kind": "stampede", serial, variant, elapsed}).
func sync_state(state: Dictionary) -> void:
	var new_variant := int(state.get("variant", 0))
	var new_serial := int(state.get("serial", 0))
	var elapsed := float(state.get("elapsed", 0.0))
	if new_variant != variant or new_serial != serial:
		variant = new_variant
		serial = new_serial
		_rebuild()
		time = elapsed
		_horn_played = false
	elif absf(elapsed - time) > SNAP_DRIFT:
		time = elapsed
	else:
		time = lerpf(time, elapsed, 0.2)
	apply_time(time)


func _process(delta: float) -> void:
	if variant < 0:
		return
	time += delta
	apply_time(time)


## Poses everything for `t` seconds after the horn. Pure rendering state, callable from tests.
func apply_time(t: float) -> void:
	if variant < 0:
		return
	time = t
	var phase := OX.phase(t)
	_lane.visible = phase == "warning" or phase == "running"
	if _lane.visible:
		var run_fraction := clampf(t / OX.WARNING, 0.0, 1.0)
		_lane_material.set_shader_parameter("scroll", t * OX.SPEED * 0.6)
		_lane_material.set_shader_parameter("urgency", run_fraction if phase == "warning" else 1.0)
	if t >= 0.0 and not _horn_played:
		_horn_played = true
		if is_inside_tree():
			_horn.global_position = _lane_centre(t)
			_horn.play()
	var running := phase == "running"
	var centroid := Vector3.ZERO
	var seen := 0
	for i in range(_oxen.size()):
		var state := OX.ox_state(variant, i, t)
		var ox := _oxen[i]
		ox.visible = not state.is_empty()
		_dust[i].emitting = ox.visible
		if state.is_empty():
			continue
		var at: Vector3 = state[0]
		var forward: Vector3 = state[1]
		ox.position = at
		# The model faces -Z, so a herd running toward +Z is turned around.
		ox.rotation.y = PI if forward.z > 0.0 else 0.0
		var travelled := OX.SPEED * (t - OX.WARNING) - float(OX.HERD[i][1])
		MODEL.animate(ox, travelled * PHASE_PER_METRE, 1.0)
		centroid += at
		seen += 1
	if is_inside_tree():
		if running and seen > 0:
			_hooves.global_position = centroid / float(seen)
			if not _hooves.playing:
				_hooves.play()
		elif _hooves.playing:
			_hooves.stop()


## Distance from `point` to the nearest running ox, in metres, or INF while none is in the lane. Lets the camera or
## HUD react to a close herd.
func nearest_ox_distance(point: Vector3) -> float:
	var best := INF
	for ox in _oxen:
		if ox.visible:
			best = minf(best, Vector2(ox.position.x, ox.position.z).distance_to(Vector2(point.x, point.z)))
	return best


func _lane_centre(_t: float) -> Vector3:
	var rect := OX.lane_rect(variant)
	var centre := rect.get_center()
	return Vector3(centre.x, 2.0, centre.y)


func _rebuild() -> void:
	_clear()
	var rect := OX.lane_rect(variant)
	_lane = MeshInstance3D.new()
	_lane.name = "LaneMarking"
	var quad := PlaneMesh.new()
	quad.size = rect.size
	_lane.mesh = quad
	_lane_material = ShaderMaterial.new()
	_lane_material.shader = Shader.new()
	_lane_material.shader.code = LANE_SHADER
	_lane_material.set_shader_parameter("direction", OX.direction(variant))
	_lane_material.set_shader_parameter("length_m", rect.size.y)
	_lane.material_override = _lane_material
	_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var centre := rect.get_center()
	_lane.position = Vector3(centre.x, 0.08, centre.y)
	# The plane's V runs along local Z, which is the lane's length.
	add_child(_lane)
	for i in range(OX.ox_count()):
		var size := float(OX.HERD[i][2])
		var ox := MODEL.build(MODEL.COATS[i % MODEL.COATS.size()])
		ox.name = "Ox%d" % i
		ox.scale = Vector3.ONE * size
		ox.visible = false
		add_child(ox)
		_oxen.append(ox)
		var dust := _make_dust()
		ox.add_child(dust)
		_dust.append(dust)


func _make_dust() -> CPUParticles3D:
	var dust := CPUParticles3D.new()
	dust.name = "Dust"
	dust.amount = 14
	dust.lifetime = 1.1
	dust.emitting = false
	dust.local_coords = false
	dust.position = Vector3(0.0, 0.1, 0.9)
	dust.direction = Vector3(0.0, 1.0, 0.8)
	dust.spread = 35.0
	dust.initial_velocity_min = 0.6
	dust.initial_velocity_max = 1.6
	dust.gravity = Vector3(0.0, 0.4, 0.0)
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.1
	var puff := SphereMesh.new()
	puff.radius = 0.28
	puff.height = 0.4
	puff.radial_segments = 6
	puff.rings = 3
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.78, 0.68, 0.52, 0.45)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material = material
	dust.mesh = puff
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return dust


func _clear() -> void:
	# Detach first: a queued node keeps its name until the frame ends, and the new herd reuses "Ox0".."Ox4".
	for ox in _oxen:
		if is_instance_valid(ox):
			remove_child(ox)
			ox.queue_free()
	_oxen.clear()
	_dust.clear()
	if is_instance_valid(_lane):
		remove_child(_lane)
		_lane.queue_free()
	_lane = null
	_lane_material = null
