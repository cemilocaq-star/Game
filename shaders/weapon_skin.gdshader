shader_type spatial;
render_mode cull_back;
// Weapon skin: a base colour with an optional pattern in a second colour. The gun models have no UV
// coordinates, so the pattern is computed from the position on the model (normalised to the weapon's
// length, so every weapon gets the same pattern density). Cheap enough for phones: no textures.

uniform vec4 base_color : source_color = vec4(0.3, 0.3, 0.3, 1.0);
uniform vec4 accent_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform int pattern = 0; // 0 plain, 1 diagonal stripes, 2 camouflage, 3 grid lines, 4 chevrons
uniform float extent = 1.0; // length of the model in its own units
uniform float density = 8.0;
uniform float metallic_amount = 0.4;
uniform float roughness_amount = 0.5;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
// Set by viewmodel_fx.gd on the first-person weapon only: fixed FOV + compressed depth (see viewmodel_surface.gdshader).
uniform bool viewmodel_enabled = false;
const float VM_FOV_COT = 1.0724; // 1 / tan(43 deg)
const float VM_DEPTH_BASE = 0.06;
const float VM_DEPTH_SLOPE = 0.04;

varying vec3 local_position;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	local_position = VERTEX / max(extent, 0.0001);
	if (viewmodel_enabled) {
		vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		float d = max(-v.z, 0.001);
		float squashed = VM_DEPTH_BASE + min(d, 1.5) * VM_DEPTH_SLOPE;
		float s = squashed / d;
		POSITION = PROJECTION_MATRIX * vec4(v.xy * (VM_FOV_COT / abs(PROJECTION_MATRIX[1][1])) * s, -squashed, 1.0);
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	float mask = 0.0;
	vec3 p = local_position;
	if (pattern == 1) {
		mask = step(0.55, fract((p.x + p.y * 0.8 + p.z * 0.8) * density * 0.5));
	} else if (pattern == 2) {
		float n = value_noise(p * density * 0.6) * 0.65 + value_noise(p * density * 1.4 + 7.3) * 0.35;
		mask = step(0.52, n);
	} else if (pattern == 3) {
		// A grid of lines on the side of the gun (x along the barrel, y up). A gun is thin in z, so a 3D
		// pattern would be nearly constant there.
		vec2 g = abs(fract(p.xy * density * 0.55) - 0.5);
		mask = step(0.4, max(g.x, g.y));
	} else if (pattern == 4) {
		float chevron = abs(fract(p.y * density * 0.5) - 0.5) * 2.0;
		mask = step(0.5, fract((p.x + chevron * 0.25) * density * 0.5));
	}
	ALBEDO = mix(base_color.rgb, accent_color.rgb, mask);
	// Metal is toned down on purpose: a fully metallic surface is black wherever the scene has nothing to
	// reflect (dark corners, night), and a gun must read as its colour everywhere. The rim adds the sheen.
	METALLIC = metallic_amount * 0.45;
	ROUGHNESS = max(roughness_amount, 0.3);
	RIM = 0.25 * metallic_amount;
	RIM_TINT = 0.6;
	EMISSION = emission_color.rgb * emission_energy * mask;
}
