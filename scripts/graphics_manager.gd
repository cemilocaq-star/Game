extends RefCounted
class_name GraphicsManager

signal quality_changed(new_quality: String)

const TIME_OF_DAY := preload("res://scripts/time_of_day.gd")
const UI_PLATFORM := preload("res://scripts/ui/ui_platform.gd")

## Share of the tribune crowd that is drawn on each tier (on top of the thinner crowd phones are built with).
const CROWD_DETAIL := {"LOW": 0.5, "MEDIUM": 0.75, "HIGH": 1.0, "ULTRA": 1.0}
## Phones and tablets draw the 3D picture smaller on the low tiers and let the screen scale it up; the HUD stays
## sharp. Fill rate is what a phone runs out of first.
const TOUCH_RENDER_SCALE := {"LOW": 0.75, "MEDIUM": 0.9, "HIGH": 1.0, "ULTRA": 1.0}

const SHADER_PATH := "res://shaders/neon_surface.gdshader"
const SETTINGS_PATH := "user://game_settings.cfg"

var quality_setting := "AUTO"
var resolved_quality := "MEDIUM"
var environment: Environment
var sunlight: DirectionalLight3D
## The arena sky and the round's time of day (scripts/time_of_day.gd). They are applied on top of the
## quality tier, so a lower tier stays cheaper at night too.
var sky_material: ProceduralSkyMaterial
var time_of_day := TIME_OF_DAY.DEFAULT
var _sample_timer := 0.0
var _low_fps_time := 0.0
var _high_fps_time := 0.0
## Phones and tablets get their own, leaner version of every tier.
var touch_profile := UI_PLATFORM.is_touch()


## What a tier switches on. Nothing here touches the HUD, the players or the event warnings: those are the same
## on every tier.
static func settings_for(quality: String, touch: bool) -> Dictionary:
	var high := quality in ["HIGH", "ULTRA"]
	return {
		"shadows": high,
		"shadow_splits": 4 if high and not touch else 2,
		"shadow_distance": (45.0 if touch else 80.0) if high else 52.0,
		"glow": high and not touch,
		"render_scale": float(TOUCH_RENDER_SCALE.get(quality, 1.0)) if touch else 1.0,
		"crowd": float(CROWD_DETAIL.get(quality, 1.0)),
		# Water ripple is the one extra per-pixel step of the water shader: desktop above the lowest tier only.
		"water_ripple": not touch and quality != "LOW",
		# Wall trim (maps/trim_visuals.gd): 1 = cornice only, 2 = plinth and cornice. Built with the map, so it follows the tier the match starts in.
		"trim": 1 if quality == "LOW" else 2,
		# Water LOD (maps/water_visuals.gd): metres beyond which falls, spray discs and foam are not drawn; the ripple surface turns flat at 60 % of it.
		"water_detail_range": 45.0 if quality == "LOW" else (75.0 if quality == "MEDIUM" else 120.0),
		# Real brick / ashlar / paving relief around the camera (maps/relief_visuals.gd): metres within which units are real geometry.
		"relief_range": 6.0 if quality == "LOW" else 9.0 if quality == "MEDIUM" else (12.0 if touch else 16.0),
		# Water sound and spray (maps/water_effects.gd): simultaneous voices, pooled spray systems, particles per system. Fixed per tier, whatever the map holds.
		"water_voices": 2 if quality == "LOW" else (3 if quality == "MEDIUM" else 4),
		"splash_systems": 1 if quality == "LOW" else (2 if (quality == "MEDIUM" or touch) else 3),
		"splash_amount": 8 if quality == "LOW" else ((12 if touch else 14) if quality == "MEDIUM" else (18 if touch else 28)),
	}


## Name of a tier on a platform, as used in the visual overhaul docs: phones are "Mobile-<tier>", the rest "Desktop-<tier>".
## The three profiles the overhaul measures are Mobile-Low (phone LOW), Mobile-Mid (phone MEDIUM) and Desktop-High (desktop HIGH).
static func profile_name(quality: String, touch: bool) -> String:
	var tiers := {"LOW": "Low", "MEDIUM": "Mid", "HIGH": "High", "ULTRA": "Ultra"}
	return ("Mobile-" if touch else "Desktop-") + str(tiers.get(quality, "Mid"))


func settings() -> Dictionary:
	return settings_for(resolved_quality, touch_profile)


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		quality_setting = str(config.get_value("graphics", "quality", "AUTO")).to_upper()
	if quality_setting not in ["AUTO", "LOW", "MEDIUM", "HIGH", "ULTRA"]:
		quality_setting = "AUTO"
	_resolve_quality()

func set_quality(value: String) -> void:
	quality_setting = value.to_upper()
	if quality_setting not in ["AUTO", "LOW", "MEDIUM", "HIGH", "ULTRA"]:
		quality_setting = "AUTO"
	_resolve_quality()
	# Load first so other sections (input sensitivity, audio volume) are preserved.
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("graphics", "quality", quality_setting)
	config.save(SETTINGS_PATH)
	_apply_quality()
	quality_changed.emit(resolved_quality)

func configure(env: Environment, sun: DirectionalLight3D) -> void:
	environment = env
	sunlight = sun
	_apply_quality()

func _resolve_quality() -> void:
	if quality_setting != "AUTO":
		resolved_quality = quality_setting
		return
	var cores := OS.get_processor_count()
	var screen := DisplayServer.screen_get_size()
	var gpu_name := RenderingServer.get_video_adapter_name().to_lower()
	if OS.has_feature("mobile"):
		if cores <= 4 or gpu_name.contains("adreno 5") or gpu_name.contains("mali-4"):
			resolved_quality = "LOW"
		elif cores >= 8 and screen.x >= 2400 and (gpu_name.contains("adreno 7") or gpu_name.contains("mali-g")):
			resolved_quality = "HIGH"
		else:
			resolved_quality = "MEDIUM"
	elif cores >= 12 and screen.x >= 2560 and (gpu_name.contains("rtx") or gpu_name.contains("radeon rx") or gpu_name.contains("apple m")):
		resolved_quality = "ULTRA"
	elif cores >= 8:
		resolved_quality = "HIGH"
	elif cores >= 6:
		resolved_quality = "MEDIUM"
	else:
		resolved_quality = "LOW"

func update_performance(delta: float) -> void:
	if quality_setting != "AUTO":
		return
	_sample_timer += delta
	if _sample_timer < 4.0:
		return
	_sample_timer = 0.0
	var fps := Engine.get_frames_per_second()
	var order := ["LOW", "MEDIUM", "HIGH", "ULTRA"]
	var index := order.find(resolved_quality)
	if fps < 42:
		_low_fps_time += 4.0
		_high_fps_time = 0.0
	elif fps > 58:
		_high_fps_time += 4.0
		_low_fps_time = 0.0
	else:
		_low_fps_time = 0.0
		_high_fps_time = 0.0
	if _low_fps_time >= 8.0 and index > 0:
		resolved_quality = order[index - 1]
		_low_fps_time = 0.0
		_apply_quality()
		quality_changed.emit(resolved_quality)
	elif _high_fps_time >= 16.0 and index >= 0 and index < order.size() - 1:
		resolved_quality = order[index + 1]
		_high_fps_time = 0.0
		_apply_quality()
		quality_changed.emit(resolved_quality)

func set_time_of_day(id: String) -> void:
	time_of_day = TIME_OF_DAY.sanitize(id)
	_apply_quality()


func _apply_quality() -> void:
	# Other systems (the soldiers' face detail) read the tier without needing this manager.
	Engine.set_meta("oxenwar_low_quality", resolved_quality == "LOW")
	var base_sun := 0.0
	var base_ambient := 0.0
	var base_fog := 0.0
	var tier := settings()
	if is_instance_valid(sunlight):
		sunlight.shadow_enabled = bool(tier.shadows)
		sunlight.light_energy = 0.9 if resolved_quality in ["HIGH", "ULTRA"] else 0.85
		sunlight.light_color = Color("#FFE6BF") # warm sun against the cool ambient fill
		# Citadel is 120 m long: on the higher PC tiers the shadows reach across the plaza (4 cascades, 80 m) so
		# buildings and crates ground each other like in a competitive map; phones and lower tiers keep a cheap setup.
		sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(tier.shadow_splits) == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sunlight.directional_shadow_max_distance = float(tier.shadow_distance)
		_apply_antialiasing()
		base_sun = sunlight.light_energy
	if is_instance_valid(environment):
		var high_quality := resolved_quality in ["HIGH", "ULTRA"]
		environment.ambient_light_energy = 0.48 if high_quality else (0.48 if resolved_quality == "MEDIUM" else 0.48)
		environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		environment.glow_enabled = bool(tier.glow)
		environment.glow_intensity = 0.72 if resolved_quality == "ULTRA" else 0.52
		environment.glow_bloom = 0.12
		environment.glow_hdr_threshold = 1.15
		environment.adjustment_enabled = true
		environment.adjustment_brightness = 1.0
		# Clean, readable colour for the flat-shaded low-poly look (not washed out on weaker devices).
		environment.adjustment_contrast = 1.08 if high_quality else 1.05
		environment.adjustment_saturation = 1.2 if high_quality else 1.16
		# Warm haze with depth: separates near and far shapes (cheap exponential fog on every tier).
		environment.fog_enabled = true
		environment.fog_light_color = Color("#D9BE98")
		environment.fog_sky_affect = 0.0
		environment.fog_density = 0.0028 if resolved_quality == "ULTRA" else (0.0022 if high_quality else 0.0018)
		base_ambient = environment.ambient_light_energy
		base_fog = environment.fog_density
	TIME_OF_DAY.apply(time_of_day, environment, sunlight, sky_material, base_sun, base_ambient, base_fog)

## Edge smoothing on the 3D viewport: 2x on HIGH, 4x on ULTRA; none on touch screens or the lower tiers
## (the pixel-art textures stay crisp and phones keep their frame time).
func _apply_antialiasing() -> void:
	if not is_instance_valid(sunlight) or not sunlight.is_inside_tree():
		return
	var viewport := sunlight.get_viewport()
	if viewport == null:
		return
	var mode := Viewport.MSAA_DISABLED
	if not DisplayServer.is_touchscreen_available():
		match resolved_quality:
			"ULTRA":
				mode = Viewport.MSAA_4X
			"HIGH":
				mode = Viewport.MSAA_2X
	viewport.msaa_3d = mode
	viewport.scaling_3d_scale = float(settings().render_scale)


func make_material(color: Color) -> Material:
	if resolved_quality == "LOW":
		var basic := StandardMaterial3D.new()
		basic.albedo_color = color
		basic.roughness = 0.78
		return basic
	var shader := load(SHADER_PATH) as Shader
	if shader == null:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = color
		return fallback
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("base_color", color)
	var strength := 0.06
	match resolved_quality:
		"HIGH":
			strength = 0.09
		"ULTRA":
			strength = 0.12
		_:
			strength = 0.06
	material.set_shader_parameter("effect_strength", strength)
	return material
