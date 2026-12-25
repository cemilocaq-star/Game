extends Node3D
## Presentation of the Energy Core in the world. It owns NO state: every look comes from the server's room snapshot
## (`bomb_planted`, `bomb_site`, `bomb_fuse`, `objective_action`, `objective_progress`, `objective_result`), so all clients
## in a room show the same thing, and nothing here is sent anywhere or decides anything. No collision, no gameplay data.
##
## Phases (server state -> look):
##   planting  objective_action plant_a/plant_b        core rises out of the base plate with the 0..3 s progress, red LED
##                                                     flickers, a ring on the ground fills with the progress
##   armed     bomb_planted                            fuse digits on the screen, LED beat gets faster as the fuse burns down
##   defusing  bomb_planted + objective_action defuse  digits frozen, blue sweep, ring fills blue, green LED fills in
##   defused   result "ENERGY CORE DEFUSED"            steady green, red LED off
## A detonation or a new round hides it. Pick-up / carry / drop are NOT shown: the server has no such state.
##
## Light: phones get no dynamic light, only the additive glow quad and ground ring (cheap, one draw call each). Desktop adds
## a single soft OmniLight3D.

const MODEL := preload("res://scripts/objective/energy_core_model.gd")
const FX_SHADER := preload("res://shaders/energy_core_fx.gdshader")
const BEAM_SHADER := preload("res://shaders/energy_core_beam.gdshader")

const PHASE_HIDDEN := "hidden"
const PHASE_PLANTING := "planting"
const PHASE_ARMED := "armed"
const PHASE_DEFUSING := "defusing"
const PHASE_DEFUSED := "defused"

const PLANT_SECONDS := 3.0
const FUSE_SECONDS := 35.0
const DEFUSED_RESULT := "ENERGY CORE DEFUSED"
## The site markers are thin discs whose top is at y = 0.045; the core stands on them.
const GROUND_OFFSET := Vector3(0.0, 0.05, 0.0)
## The model is 0.9 m wide; in the world it is drawn this much larger so it is chunky and readable across a site.
const WORLD_SCALE := 1.5
## The light column: tall enough to clear low walls and crates, thin enough not to be a wall of light.
## The column starts above the antenna tip: a translucent quad through the body would haze half of it.
const BEAM_START := 0.9
const BEAM_HEIGHT := 8.0
const BEAM_WIDTH := 1.8

## Seven-segment glyphs, bit order a b c d e f g (bit 0 = a).
const GLYPHS := {"0": 63, "1": 6, "2": 91, "3": 79, "4": 102, "5": 109, "6": 125, "7": 7, "8": 127, "9": 111, "-": 64, " ": 0}

const COLOR_PLANTING := Color("#FF9A3C")
const COLOR_ARMED := Color("#FF4A2B")
const COLOR_DEFUSING := Color("#3F8CFF")
const COLOR_DEFUSED := Color("#3CFF6A")

var site_id := ""
var phase := PHASE_HIDDEN
var use_light := true

var _body: Node3D
var _mesh_instance: MeshInstance3D
var _glow: MeshInstance3D
var _ring: MeshInstance3D
var _beam: MeshInstance3D
var _light: OmniLight3D
var _core_material: ShaderMaterial
var _glow_material: ShaderMaterial
var _ring_material: ShaderMaterial
var _beam_material: ShaderMaterial
var _time := 0.0
var _beat := 0.0
var _fuse := 0.0
var _progress := 0.0
var _flash := 0.0
var _settle := 1.0


# ---------------------------------------------------------------- pure mapping (unit tested)

static func phase_of(snapshot: Dictionary) -> String:
	var action := str(snapshot.get("objective_action", ""))
	if bool(snapshot.get("bomb_planted", false)):
		return PHASE_DEFUSING if action == "defuse" else PHASE_ARMED
	if action == "plant_a" or action == "plant_b":
		return PHASE_PLANTING
	if str(snapshot.get("objective_result", "")) == DEFUSED_RESULT and not str(snapshot.get("bomb_site", "")).is_empty():
		return PHASE_DEFUSED
	return PHASE_HIDDEN


## "A" or "B": the site being planted on, otherwise the planted one.
static func site_of(snapshot: Dictionary) -> String:
	var action := str(snapshot.get("objective_action", ""))
	if not bool(snapshot.get("bomb_planted", false)) and (action == "plant_a" or action == "plant_b"):
		return "A" if action == "plant_a" else "B"
	var site := str(snapshot.get("bomb_site", ""))
	return site if site == "A" or site == "B" else ""


## Two characters for the seven-segment screen: the fuse in whole seconds (rounded up, as the HUD does), dashes otherwise.
static func screen_text(phase_name: String, fuse: float) -> String:
	if phase_name == PHASE_ARMED or phase_name == PHASE_DEFUSING:
		return "%02d" % clampi(ceili(fuse), 0, 99)
	return "--"


static func segments_mask(text: String) -> int:
	var mask := 0
	for digit in range(mini(text.length(), 2)):
		mask |= int(GLYPHS.get(text[digit], 0)) << (digit * 7)
	return mask


## LED beats per second: slow with a full fuse, frantic at the end.
static func beat_rate(fuse: float) -> float:
	var burnt := 1.0 - clampf(fuse / FUSE_SECONDS, 0.0, 1.0)
	return lerpf(1.1, 8.0, burnt * burnt)


static func rise_of(phase_name: String, progress: float) -> float:
	if phase_name != PHASE_PLANTING:
		return 1.0
	var t := clampf(progress / PLANT_SECONDS, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Everything the shader and the effects need for one frame.
static func pose_for(phase_name: String, fuse: float, progress: float, beat: float, time: float) -> Dictionary:
	var fraction := clampf(progress / PLANT_SECONDS, 0.0, 1.0)
	var beat_on := 1.0 if fposmod(beat, 1.0) < 0.35 else 0.06
	var pose := {"phase": phase_name, "rise": rise_of(phase_name, progress), "leds": Vector3.ZERO, "screen_glow": 1.0,
		"text": screen_text(phase_name, fuse), "glow": 0.0, "beam": 0.0, "ring_fill": 0.0, "ring": 0.0, "tint": COLOR_ARMED, "light": 0.0}
	match phase_name:
		PHASE_PLANTING:
			var flicker := 1.0 if fposmod(time * 5.0, 1.0) < 0.5 else 0.15
			pose.leds = Vector3(flicker, 0.0, 0.0)
			pose.glow = 0.12 + 0.3 * fraction
			pose.beam = 0.5 * fraction
			pose.ring = 0.9
			pose.ring_fill = fraction
			pose.tint = COLOR_PLANTING
			pose.light = 0.4 * fraction
		PHASE_ARMED:
			pose.leds = Vector3(beat_on, 0.0, 0.0)
			pose.screen_glow = 1.0 if (fuse > 5.0 or fposmod(time * 4.0, 1.0) < 0.7) else 0.35
			pose.glow = 0.45 + 0.6 * (1.0 if beat_on > 0.5 else 0.0)
			pose.beam = 0.85 + 0.5 * (1.0 if beat_on > 0.5 else 0.0)
			pose.ring = 0.55 + 0.35 * (1.0 if beat_on > 0.5 else 0.0)
			pose.ring_fill = 1.0
			pose.tint = COLOR_ARMED
			pose.light = 1.0 if beat_on > 0.5 else 0.25
		PHASE_DEFUSING:
			var sweep := 0.5 + 0.5 * sin(time * 9.0)
			pose.leds = Vector3(0.10, fraction, 0.35 + 0.65 * sweep)
			pose.glow = 0.5
			pose.beam = 0.9
			pose.ring = 0.9
			pose.ring_fill = fraction
			pose.tint = COLOR_DEFUSING
			pose.light = 0.6
		PHASE_DEFUSED:
			pose.leds = Vector3(0.0, 1.0, 0.0)
			pose.screen_glow = 0.55
			pose.glow = 0.3
			pose.beam = 0.3
			pose.ring = 0.6
			pose.ring_fill = 1.0
			pose.tint = COLOR_DEFUSED
			pose.light = 0.35
	pose.segments = segments_mask(str(pose.text))
	return pose


# ---------------------------------------------------------------- node

func setup(site: String, with_light: bool) -> void:
	site_id = site
	use_light = with_light
	name = "EnergyCore_" + site
	scale = Vector3.ONE * WORLD_SCALE
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "CoreMesh"
	_mesh_instance.mesh = MODEL.build()
	_core_material = _mesh_instance.mesh.surface_get_material(0)
	_body.add_child(_mesh_instance)
	_glow_material = _fx_material(0)
	_glow = MeshInstance3D.new()
	_glow.name = "Glow"
	var glow_quad := QuadMesh.new()
	glow_quad.size = Vector2.ONE * 3.2
	_glow.mesh = glow_quad
	_glow.material_override = _glow_material
	_glow.position.y = 0.42
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)
	_ring_material = _fx_material(1)
	_ring = MeshInstance3D.new()
	_ring.name = "Ring"
	var ring_quad := QuadMesh.new()
	ring_quad.size = Vector2.ONE * 2.2
	ring_quad.orientation = PlaneMesh.FACE_Y
	_ring.mesh = ring_quad
	_ring.material_override = _ring_material
	_ring.position.y = 0.03
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_beam_material = ShaderMaterial.new()
	_beam_material.shader = BEAM_SHADER
	_beam = MeshInstance3D.new()
	_beam.name = "Beam"
	_beam.mesh = _beam_mesh(BEAM_HEIGHT, BEAM_WIDTH)
	_beam.material_override = _beam_material
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.position.y = BEAM_START
	add_child(_beam)
	if use_light:
		_light = OmniLight3D.new()
		_light.name = "Light"
		_light.position.y = 0.9
		_light.omni_range = 7.0
		_light.shadow_enabled = false
		add_child(_light)
	visible = false


## Two crossed vertical quads, origin at the base; UV.x across, UV.y 0 at the base and 1 at the top.
static func _beam_mesh(height: float, width: float) -> ArrayMesh:
	var positions := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for axis in range(2):
		var side := Vector3(width * 0.5, 0.0, 0.0) if axis == 0 else Vector3(0.0, 0.0, width * 0.5)
		var base := positions.size()
		positions.append_array([-side, side, side + Vector3(0.0, height, 0.0), -side + Vector3(0.0, height, 0.0)])
		uvs.append_array([Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)])
		var normal := Vector3(0.0, 0.0, 1.0) if axis == 0 else Vector3(1.0, 0.0, 0.0)
		normals.append_array([normal, normal, normal, normal])
		indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _fx_material(kind: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FX_SHADER
	material.set_shader_parameter("kind", kind)
	return material


## Feeds the room snapshot (the dictionary `_client_receive_snapshot` builds). Returns whether the core is shown.
func apply_state(snapshot: Dictionary) -> bool:
	var next := phase_of(snapshot)
	if next != phase:
		_on_phase_changed(phase, next)
		phase = next
	_progress = float(snapshot.get("objective_progress", 0.0))
	var reported := float(snapshot.get("bomb_fuse", 0.0))
	if absf(reported - _fuse) > 0.3 or next != PHASE_ARMED:
		_fuse = reported # the local countdown between snapshots only drifts a fraction of a second
	visible = phase != PHASE_HIDDEN
	return visible


func _on_phase_changed(from: String, to: String) -> void:
	if to == PHASE_ARMED and from == PHASE_PLANTING:
		_settle = 0.0 # a short squash when the core clicks into place
		_flash = 1.0
	elif to == PHASE_DEFUSED:
		_flash = 1.0
	elif to == PHASE_PLANTING:
		_beat = 0.0


func _process(delta: float) -> void:
	if phase == PHASE_HIDDEN:
		return
	advance(delta)
	apply_pose(pose_for(phase, _fuse, _progress, _beat, _time))


## Moves the local clocks forward (the fuse counts down between snapshots, the beat follows the fuse).
func advance(delta: float) -> void:
	_time += delta
	if phase == PHASE_ARMED:
		_fuse = maxf(0.0, _fuse - delta)
		_beat += delta * beat_rate(_fuse)
	_flash = maxf(0.0, _flash - delta * 3.0)
	_settle = minf(1.0, _settle + delta * 4.0)


func apply_pose(pose: Dictionary) -> void:
	var rise: float = pose.rise
	_body.position.y = lerpf(-0.2, 0.0, rise)
	var base := lerpf(0.6, 1.0, rise)
	var squash := 1.0 - 0.14 * sin(_settle * PI) # 1.0 once settled
	_body.scale = Vector3(base * (2.0 - squash), base * squash, base * (2.0 - squash))
	_core_material.set_shader_parameter("leds", pose.leds)
	_core_material.set_shader_parameter("segments_mask", int(pose.segments))
	_core_material.set_shader_parameter("screen_glow", float(pose.screen_glow))
	var tint: Color = pose.tint
	var flash_boost := 1.0 + _flash
	_glow_material.set_shader_parameter("tint", tint)
	_glow_material.set_shader_parameter("intensity", float(pose.glow) * flash_boost)
	_beam_material.set_shader_parameter("tint", tint)
	_beam_material.set_shader_parameter("intensity", float(pose.beam) * flash_boost)
	_ring_material.set_shader_parameter("tint", tint)
	_ring_material.set_shader_parameter("intensity", float(pose.ring))
	_ring_material.set_shader_parameter("fill", float(pose.ring_fill))
	if is_instance_valid(_light):
		_light.light_color = tint
		_light.light_energy = float(pose.light) * 1.6 * flash_boost
