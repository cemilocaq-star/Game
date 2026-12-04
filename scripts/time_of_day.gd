extends RefCounted
## Time-of-day presets for the arena: sun, sky, ambient light and haze. Purely visual (the server never
## looks at it), but the server picks it per round so every player in a room sees the same light.
##
## Every preset keeps the arena readable: even the night is lit well enough to see a player across the
## plaza (tests/test_time_of_day.gd checks a minimum brightness for the sun, the ambient light and the sky).

const DEFAULT := "day"

const PRESETS := {
	"day": {
		"label": "MIDDAY", "sun_rotation": Vector3(-48.0, -32.0, 0.0), "sun_color": Color("#FFE6BF"), "sun_scale": 1.0,
		"ambient_color": Color(0.45, 0.56, 0.82), "ambient_scale": 1.0,
		"sky_top": Color("#2F5F8F"), "sky_horizon": Color("#E3B887"),
		"fog_color": Color("#D9BE98"), "fog_scale": 1.0, "exposure": 1.0,
	},
	"sunset": {
		"label": "SUNSET", "sun_rotation": Vector3(-11.0, -72.0, 0.0), "sun_color": Color("#FF9A55"), "sun_scale": 1.25,
		"ambient_color": Color(0.62, 0.48, 0.62), "ambient_scale": 0.9,
		"sky_top": Color("#3B3F7C"), "sky_horizon": Color("#F08A5D"),
		"fog_color": Color("#D98A66"), "fog_scale": 1.3, "exposure": 1.0,
	},
	"overcast": {
		"label": "OVERCAST", "sun_rotation": Vector3(-62.0, 20.0, 0.0), "sun_color": Color("#DCE6F0"), "sun_scale": 0.55,
		"ambient_color": Color(0.62, 0.66, 0.72), "ambient_scale": 1.25,
		"sky_top": Color("#6F7F90"), "sky_horizon": Color("#B8C0C8"),
		"fog_color": Color("#A9B2BC"), "fog_scale": 2.2, "exposure": 1.0,
	},
	"night": {
		"label": "MOONLIT NIGHT", "sun_rotation": Vector3(-38.0, 42.0, 0.0), "sun_color": Color("#A9C0FF"), "sun_scale": 0.55,
		"ambient_color": Color(0.34, 0.42, 0.68), "ambient_scale": 1.35,
		"sky_top": Color("#060B22"), "sky_horizon": Color("#22346A"),
		"fog_color": Color("#1E2B55"), "fog_scale": 1.6, "exposure": 1.12,
	},
}


static func ids() -> Array[String]:
	var result: Array[String] = []
	for id in PRESETS.keys():
		result.append(str(id))
	return result


static func is_valid(id: String) -> bool:
	return PRESETS.has(id)


static func sanitize(id: String) -> String:
	return id if PRESETS.has(id) else DEFAULT


static func preset(id: String) -> Dictionary:
	return PRESETS[sanitize(id)]


static func label(id: String) -> String:
	return str(preset(id).label)


## Applies a preset on top of the quality settings that graphics_manager.gd has already applied
## (`base_*` are those values, so a low quality tier stays cheaper at night too).
static func apply(id: String, environment: Environment, sun: DirectionalLight3D, sky: ProceduralSkyMaterial, base_sun_energy: float, base_ambient_energy: float, base_fog_density: float) -> void:
	var p := preset(id)
	if is_instance_valid(sun):
		sun.rotation_degrees = p.sun_rotation
		sun.light_color = p.sun_color
		sun.light_energy = base_sun_energy * float(p.sun_scale)
	if environment != null:
		environment.ambient_light_color = p.ambient_color
		environment.ambient_light_energy = base_ambient_energy * float(p.ambient_scale)
		environment.fog_light_color = p.fog_color
		environment.fog_density = base_fog_density * float(p.fog_scale)
		environment.adjustment_brightness = float(p.exposure)
	if sky != null:
		sky.sky_top_color = p.sky_top
		sky.sky_horizon_color = p.sky_horizon
		sky.ground_horizon_color = p.sky_horizon
		sky.ground_bottom_color = Color(p.sky_horizon).darkened(0.4)
