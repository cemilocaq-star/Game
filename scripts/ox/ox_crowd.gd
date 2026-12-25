extends Node3D
## The tribunes: two stands of spectators outside the Citadel walls, blue supporters on the west side and red on the
## east, in ox-horn caps. They rise above the wall crown so they show over the battlements, and they react to the match:
## a kill makes the killer's side jump and wave, a streak or a round win sends a wave and a roar along the stand.
##
## Cost: each side is one MultiMesh (one draw call) with a vertex shader that does all the movement, plus one merged
## stand mesh. No physics, no shadows, nothing on the server. `density` lowers the head count on touch devices.

const MODEL := preload("res://scripts/ox/ox_model.gd")
const AUDIO := preload("res://scripts/ox/ox_audio.gd")
const AUDIO_BUSES := preload("res://scripts/audio_buses.gd")

## Stand layout, in metres. x is the distance of the first tier from the arena centre line (the wall is at 80.7).
const STAND_X0 := 84.0
const TIERS := 8
const TIER_DEPTH := 2.3
const TIER_RISE := 2.6
const TIER_BASE := 5.0
const FIRST_POPULATED_TIER := 3
const Z_HALF_SPAN := 44.0
const SPACING := 1.7

const TEAMS := ["blue", "red"]
const JERSEY := {"blue": Color("#3F6FD6"), "red": Color("#D2483A")}
const TIMBER := Color("#6A4B33")
const TIMBER_DARK := Color("#4A3524")

const SHADER := """
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
uniform vec4 jersey : source_color = vec4(0.25, 0.43, 0.84, 1.0);
uniform float excite = 0.0;
uniform float wave_pos = -999.0;
uniform float wave_amp = 0.0;
varying vec4 tint;
void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float shade = INSTANCE_CUSTOM.y;
	float rate = INSTANCE_CUSTOM.z;
	float lively = 0.12 + excite;
	float t = TIME * (2.2 + 4.5 * excite) * rate + phase;
	float hop = abs(sin(t)) * (0.04 + 0.34 * excite);
	vec3 origin = MODEL_MATRIX[3].xyz;
	float front = exp(-pow(origin.z - wave_pos, 2.0) / 26.0) * wave_amp;
	hop += front * 0.75;
	float arm = step(0.27, abs(VERTEX.x)) * step(0.45, VERTEX.y);
	VERTEX.y += hop + arm * (lively * 0.55 * (0.6 + 0.4 * sin(t * 1.7)) + front * 0.5);
	VERTEX.x += sign(VERTEX.x) * arm * lively * 0.12;
	float mask = COLOR.a;
	tint = vec4(mix(COLOR.rgb, jersey.rgb * (0.78 + 0.4 * shade), mask), 1.0);
	tint.rgb *= mix(0.88 + 0.24 * shade, 1.0, mask);
}
void fragment() {
	ALBEDO = tint.rgb;
	ROUGHNESS = 1.0;
}
"""

## 0..1 how worked up each stand is. Decays by itself.
var excitement := {"blue": 0.0, "red": 0.0}
var _waves := {"blue": -1.0, "red": -1.0}
var _materials := {}
var _crowds := {}
var _roar := {}
var _roar_ready := {"blue": 0.0, "red": 0.0}
var _clock := 0.0
var density := 1.0

static var _figure_mesh: ArrayMesh
static var _shader: Shader


func setup(new_density: float = 1.0) -> void:
	density = clampf(new_density, 0.25, 1.0)
	name = "TribuneCrowd"
	for index in range(TEAMS.size()):
		var team: String = TEAMS[index]
		var sign := -1.0 if team == "blue" else 1.0
		var stand := MeshInstance3D.new()
		stand.name = "Stand_" + team
		stand.mesh = _stand_mesh(sign, JERSEY[team])
		stand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(stand)
		var crowd := MultiMeshInstance3D.new()
		crowd.name = "Crowd_" + team
		crowd.multimesh = _crowd_multimesh(team, sign)
		var material := ShaderMaterial.new()
		material.shader = _get_shader()
		material.set_shader_parameter("jersey", JERSEY[team])
		crowd.material_override = material
		crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crowd.custom_aabb = AABB(Vector3(minf(sign * STAND_X0, sign * (STAND_X0 + TIERS * TIER_DEPTH)) - 2.0, 0.0, -Z_HALF_SPAN - 3.0), Vector3(TIERS * TIER_DEPTH + 4.0, 34.0, Z_HALF_SPAN * 2.0 + 6.0))
		add_child(crowd)
		_materials[team] = material
		_crowds[team] = crowd
		var roar := AudioStreamPlayer3D.new()
		roar.name = "Roar_" + team
		roar.stream = AUDIO.stream("crowd_cheer")
		roar.position = Vector3(sign * (STAND_X0 + 10.0), 14.0, 0.0)
		roar.max_distance = 260.0
		roar.unit_size = 55.0
		roar.volume_db = -6.0
		roar.bus = AUDIO_BUSES.bus_or_master(AUDIO_BUSES.EVENTS)
		add_child(roar)
		_roar[team] = roar
		# The standards: a pole with a crest above the top tier, facing the arena.
		for z in [-30.0, 0.0, 30.0]:
			add_child(_standard(sign, z, JERSEY[team]))


static func _get_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	return _shader


## One spectator, about 1.75 m tall, facing +Z. Vertex alpha 1 marks the parts that take the team colour.
static func figure_mesh() -> ArrayMesh:
	if _figure_mesh != null:
		return _figure_mesh
	var parts := MODEL._blank()
	# Alpha 0 = a fixed colour, alpha 1 = takes the team colour (see the shader).
	var skin := Color("#E2B58C", 0.0)
	var trousers := Color("#3A3430", 0.0)
	var jersey_mask := Color(1.0, 1.0, 1.0, 1.0)
	MODEL._add(parts, MODEL._box(Vector3(0.40, 0.70, 0.24), Vector3(0.0, 0.35, 0.0)), trousers)
	MODEL._add(parts, MODEL._box(Vector3(0.50, 0.62, 0.28), Vector3(0.0, 1.01, 0.0)), jersey_mask)
	for side in [-1.0, 1.0]:
		MODEL._add(parts, MODEL._box(Vector3(0.12, 0.50, 0.14), Vector3(side * 0.32, 0.86, 0.0)), jersey_mask)
	MODEL._add(parts, MODEL._sphere(0.17, 0.18, 0.17, Vector3(0.0, 1.55, 0.0), 2, 6), skin)
	# The cap and its two horns: the horns are what makes the crowd read as OxenWar's.
	MODEL._add(parts, MODEL._box(Vector3(0.36, 0.10, 0.36), Vector3(0.0, 1.74, 0.0)), jersey_mask)
	for side in [-1.0, 1.0]:
		MODEL._add(parts, MODEL._box(Vector3(0.20, 0.07, 0.07), Vector3(side * 0.24, 1.82, 0.0), Vector3(0.0, 0.0, side * 0.65)), Color(MODEL.BONE, 0.0))
	_figure_mesh = MODEL._commit(_without_undersides(parts), null)
	return _figure_mesh


## Drops the triangles that face straight down: nobody looks up at a spectator from below the feet, and with
## hundreds of them the saving counts.
static func _without_undersides(parts: Dictionary) -> Dictionary:
	var kept := MODEL._blank()
	var positions: PackedVector3Array = parts.positions
	var normals: PackedVector3Array = parts.normals
	var colors: PackedColorArray = parts.colors
	for index in range(0, positions.size(), 3):
		if normals[index].y < -0.9:
			continue
		for corner in range(3):
			kept.positions.append(positions[index + corner])
			kept.normals.append(normals[index + corner])
			kept.colors.append(colors[index + corner])
	return kept


static func triangles_per_figure() -> int:
	return (figure_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


func figure_count() -> int:
	var total := 0
	for team: String in TEAMS:
		total += (_crowds[team] as MultiMeshInstance3D).multimesh.instance_count
	return total


## Where every spectator of a stand stands: [transform, custom data] pairs. Pure, so tests can read the layout (a
## headless renderer keeps no MultiMesh buffers).
static func layout(team: String, new_density: float) -> Array:
	var sign := -1.0 if team == "blue" else 1.0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("crowd_" + team)
	var spacing := SPACING / clampf(new_density, 0.25, 1.0)
	var per_row := int(floor(Z_HALF_SPAN * 2.0 / spacing)) + 1
	# A figure faces +Z; the west stand looks east (+X), the east stand west.
	var facing := PI * 0.5 if sign < 0.0 else -PI * 0.5
	var out := []
	for tier in range(FIRST_POPULATED_TIER, TIERS):
		var top := TIER_BASE + TIER_RISE * float(tier)
		var x := sign * (STAND_X0 + TIER_DEPTH * (float(tier) + 0.5))
		for slot in range(per_row):
			var z := -Z_HALF_SPAN + float(slot) * spacing + rng.randf_range(-0.25, 0.25)
			var size := rng.randf_range(0.92, 1.08)
			var basis := Basis(Vector3.UP, facing + rng.randf_range(-0.18, 0.18)).scaled(Vector3.ONE * size)
			var at := Vector3(x + rng.randf_range(-0.3, 0.3), top, z)
			out.append([Transform3D(basis, at), Color(rng.randf() * TAU, rng.randf(), rng.randf_range(0.8, 1.25), 0.0)])
	# Mixed up, so that drawing only the first part of the list thins the whole stand evenly.
	for index in range(out.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var swap: Array = out[index]
		out[index] = out[other]
		out[other] = swap
	return out


## Draws only this share of the spectators (the graphics tier's choice). The stands themselves stay.
func set_detail(fraction: float) -> void:
	for team: String in _crowds:
		var multimesh: MultiMesh = (_crowds[team] as MultiMeshInstance3D).multimesh
		multimesh.visible_instance_count = -1 if fraction >= 1.0 else int(round(multimesh.instance_count * clampf(fraction, 0.0, 1.0)))


## Sends a shader value only when it changed: the stands are quiet most of the match.
static func _send(material: ShaderMaterial, parameter: String, value: float) -> void:
	var current: Variant = material.get_shader_parameter(parameter)
	if current == null or not is_equal_approx(float(current), value):
		material.set_shader_parameter(parameter, value)


func _crowd_multimesh(team: String, _sign: float) -> MultiMesh:
	var spectators := layout(team, density)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	# Instance colours stay white: the GL compatibility renderer drops the mesh's vertex colours (COLOR reads 0) for a
	# MultiMesh without them, and the shader needs them for the team-colour mask.
	multimesh.use_colors = true
	multimesh.mesh = figure_mesh()
	multimesh.instance_count = spectators.size()
	for index in range(spectators.size()):
		multimesh.set_instance_transform(index, spectators[index][0])
		multimesh.set_instance_custom_data(index, spectators[index][1])
		multimesh.set_instance_color(index, Color.WHITE)
	return multimesh


## The stepped stand: one merged mesh of tier boxes, a back rail and posts.
static func _stand_mesh(sign: float, accent: Color) -> ArrayMesh:
	var parts := MODEL._blank()
	for tier in range(TIERS):
		var top := TIER_BASE + TIER_RISE * float(tier)
		var x := sign * (STAND_X0 + TIER_DEPTH * (float(tier) + 0.5))
		MODEL._add(parts, MODEL._box(Vector3(TIER_DEPTH, top, Z_HALF_SPAN * 2.0 + 6.0), Vector3(x, top * 0.5, 0.0)), TIMBER if tier % 2 == 0 else TIMBER_DARK)
		# A strip of team colour along the lip of every tier.
		MODEL._add(parts, MODEL._box(Vector3(0.12, 0.35, Z_HALF_SPAN * 2.0 + 6.0), Vector3(sign * (STAND_X0 + TIER_DEPTH * float(tier) - 0.02), top - 0.2, 0.0)), accent)
	var back_x := sign * (STAND_X0 + TIER_DEPTH * float(TIERS) + 0.2)
	var back_top := TIER_BASE + TIER_RISE * float(TIERS - 1)
	MODEL._add(parts, MODEL._box(Vector3(0.3, 2.2, Z_HALF_SPAN * 2.0 + 6.0), Vector3(back_x, back_top + 1.1, 0.0)), TIMBER_DARK)
	return MODEL._commit(parts, MODEL.material())


static func _standard(sign: float, z: float, field: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Standard"
	var top := TIER_BASE + TIER_RISE * float(TIERS - 1)
	var x := sign * (STAND_X0 + TIER_DEPTH * float(TIERS) + 0.2)
	root.position = Vector3(x, top, z)
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.12
	pole_mesh.bottom_radius = 0.16
	pole_mesh.height = 11.0
	pole_mesh.radial_segments = 6
	pole_mesh.rings = 1
	pole.mesh = pole_mesh
	pole.position.y = 5.5
	var pole_material := StandardMaterial3D.new()
	pole_material.albedo_color = TIMBER_DARK
	pole.material_override = pole_material
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pole)
	var crest := MODEL.crest(4.2, field.darkened(0.25))
	crest.position = Vector3(-sign * 0.35, 8.6, 0.0)
	# The crest faces +Z; turn it to look into the arena.
	crest.rotation.y = PI * 0.5 if sign < 0.0 else -PI * 0.5
	crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(crest)
	return root


## The match did something one side cheers for. `team` is "blue", "red" or "" (both sides). `strength` 0..1.
func react(team: String, strength: float, with_roar: bool = false) -> void:
	for side: String in TEAMS:
		if team != "" and team != side:
			continue
		excitement[side] = maxf(float(excitement[side]), clampf(strength, 0.0, 1.0))
		if with_roar:
			roar(side, strength)


## A wave of jumping spectators that runs along the stand (north to south).
func wave(team: String) -> void:
	for side: String in TEAMS:
		if team == "" or team == side:
			_waves[side] = 0.0


func roar(side: String, strength: float) -> void:
	if not _roar.has(side) or _clock < float(_roar_ready[side]):
		return
	_roar_ready[side] = _clock + 1.2
	var player: AudioStreamPlayer3D = _roar[side]
	player.volume_db = lerpf(-16.0, -4.0, clampf(strength, 0.0, 1.0))
	if is_inside_tree():
		player.play()


func _process(delta: float) -> void:
	step(delta)


## Advances the reactions. Separate from _process so tests can drive it.
func step(delta: float) -> void:
	_clock += delta
	for side: String in TEAMS:
		var material: ShaderMaterial = _materials.get(side)
		if material == null:
			continue
		excitement[side] = maxf(0.0, float(excitement[side]) - delta * 0.35)
		_send(material, "excite", float(excitement[side]))
		var progress: float = _waves[side]
		if progress >= 0.0:
			progress += delta
			_waves[side] = progress if progress < 8.0 else -1.0
			_send(material, "wave_pos", -Z_HALF_SPAN - 8.0 + progress * 14.0)
			_send(material, "wave_amp", 1.0 if progress < 8.0 else 0.0)
		else:
			_send(material, "wave_amp", 0.0)
