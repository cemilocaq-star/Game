shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque, specular_schlick_ggx;
// Water for the canal, the fountain basin and the well (IP-6, second pass: "game water").
// Per-pixel wave normals from a tiled normal/height map (two scrolling layers; one on phones), a depth cue from the distance
// to the shore (shallow turquoise near the edge, deep teal in the middle, the bed shows through the shallows), a Fresnel term
// that turns the surface into sky towards the horizon, sharp sun glints (low roughness), a soft inner glow, and shore and crest
// foam that laps with the waves. No screen, depth or reflection textures are read: phones run the same shader with ripple = 0
// (one wave layer, gentler waves), which still has per-pixel normals, Fresnel and the depth cue.

uniform sampler2D waves : repeat_enable, filter_linear_mipmap;   // RG = normal tilt (0.5 = flat), B = height
uniform vec4 deep_color : source_color = vec4(0.04, 0.30, 0.46, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.20, 0.72, 0.78, 1.0);
uniform vec4 foam_color : source_color = vec4(0.94, 0.99, 1.0, 1.0);
uniform vec4 sky_color : source_color = vec4(0.55, 0.78, 1.0, 1.0);
uniform vec2 flow = vec2(0.6, 0.0);        // metres per second, world x/z
uniform float noise_scale = 0.32;           // wave repeats per metre
uniform int shape = 0;                      // 0 box (half_extent), 1 round (radius)
uniform vec2 half_extent = vec2(1.0, 1.0);
uniform float radius = 1.0;
uniform float foam_width = 0.4;
uniform float depth_fade = 1.2;             // metres from the shore to full depth colour
uniform float ripple = 1.0;                 // 1 desktop (two wave layers), 0 phones and far twins (one layer)
uniform float time_override = -1.0;         // >= 0 freezes TIME for deterministic captures

varying vec3 local_pos;
varying vec3 world_pos;

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = time_override >= 0.0 ? time_override : TIME;
	vec2 p = world_pos.xz * noise_scale;
	vec2 drift = flow * t * noise_scale;
	vec4 a = texture(waves, p + drift);
	vec2 tilt = (a.rg - 0.5) * 2.0;
	float h = a.b;
	if (ripple > 0.0) {
		vec4 b = texture(waves, p * 1.83 + vec2(0.37, 0.11) - vec2(drift.y, drift.x) * 0.6 + vec2(t * 0.012, 0.0));
		tilt += (b.rg - 0.5) * 1.4;
		h = h * 0.6 + b.b * 0.4;
	}
	tilt *= mix(0.55, 1.0, ripple);
	// world-space tilt to view space (the surfaces are horizontal)
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tilt.x, 0.0, tilt.y, 0.0)).xyz * 0.9);

	float edge = shape == 0 ? min(half_extent.x - abs(local_pos.x), half_extent.y - abs(local_pos.z)) : (1.0 - length(local_pos.xz)) * radius;
	float depth01 = smoothstep(0.0, depth_fade, edge);
	vec3 colour = mix(shallow_color.rgb, deep_color.rgb, depth01);
	// light wobbling in the shallows (cheap stand-in for caustics)
	colour += shallow_color.rgb * 0.18 * smoothstep(0.5, 0.9, h) * (1.0 - depth01);

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	colour = mix(colour, sky_color.rgb, clamp(fresnel * 0.85, 0.0, 0.85));

	// foam: laps at the shore, breaks up on the wave height, plus bright crests where the flow is fast
	float lap = 0.5 + 0.5 * sin(t * 1.3 + h * 6.28);
	float shore = smoothstep(foam_width * (0.75 + 0.35 * lap), 0.0, edge) * smoothstep(0.28, 0.6, h + 0.25 * tilt.x);
	float crest = smoothstep(0.82, 0.95, h) * 0.5;
	float foam = clamp(shore + crest, 0.0, 1.0);
	colour = mix(colour, foam_color.rgb, foam);

	ALBEDO = colour;
	EMISSION = shallow_color.rgb * 0.10 * (1.0 - depth01) * (1.0 - foam);
	ROUGHNESS = mix(0.05, 0.55, foam);
	SPECULAR = 0.85;
	ALPHA = clamp(mix(0.58, 0.94, depth01) + fresnel * 0.25 + foam, 0.0, 1.0);
}
