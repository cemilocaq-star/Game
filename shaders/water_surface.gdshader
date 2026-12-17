shader_type spatial;
render_mode cull_back, depth_draw_opaque, specular_schlick_ggx;
// Flowing water for canal, fountain basin and well (IP-6). Opaque, two noise reads, no screen or depth textures,
// so the phone profile is the same shader with `ripple` = 0 (no derivative bump). The surface stays inside the map's
// flat, pixel-poster palette: two blues, white foam along every shore and on moving crests.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec4 deep_color : source_color = vec4(0.12, 0.42, 0.62, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.26, 0.66, 0.80, 1.0);
uniform vec4 foam_color : source_color = vec4(0.92, 0.98, 1.0, 1.0);
uniform vec2 flow = vec2(0.6, 0.0);        // metres per second, world x/z
uniform float noise_scale = 0.32;           // noise repeats per metre
uniform int shape = 0;                      // 0 box (half_extent), 1 round (radius)
uniform vec2 half_extent = vec2(1.0, 1.0);
uniform float radius = 1.0;
uniform float foam_width = 0.4;
uniform float ripple = 1.0;                 // 0 on phones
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
	float n1 = texture(noise, p + flow * t * noise_scale).r;
	float n2 = texture(noise, p * 1.73 + vec2(0.37, 0.11) - flow.yx * 0.55 * t * noise_scale).g;
	float h = n1 * 0.6 + n2 * 0.4;
	float edge = shape == 0 ? min(half_extent.x - abs(local_pos.x), half_extent.y - abs(local_pos.z)) : (1.0 - length(local_pos.xz)) * radius;
	// shore foam breaks up with the noise so it laps instead of forming a hard line
	float shore = smoothstep(foam_width, 0.0, edge) * smoothstep(0.30, 0.62, h + 0.25 * (n2 - 0.5));
	float crest = smoothstep(0.80, 0.92, h) * 0.55;
	vec3 colour = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.25, 0.75, h));
	colour = mix(colour, foam_color.rgb, clamp(shore + crest, 0.0, 1.0));
	ALBEDO = colour;
	ROUGHNESS = mix(0.12, 0.6, clamp(shore + crest, 0.0, 1.0));
	SPECULAR = 0.65;
	if (ripple > 0.0) {
		vec2 g = vec2(dFdx(h), dFdy(h)) * ripple * 9.0;
		NORMAL = normalize(NORMAL - vec3(g, 0.0));
	}
}
