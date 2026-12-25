shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded, depth_draw_never;
// Foam where a waterfall lands (IP-6): a flat disc on the water with rings that spread and fade, broken by noise.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec4 foam_color : source_color = vec4(0.96, 0.99, 1.0, 1.0);
uniform float ring_count = 2.6;
uniform float speed = 0.55;
uniform float opacity = 0.9;
uniform float time_override = -1.0;

void fragment() {
	float t = time_override >= 0.0 ? time_override : TIME;
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float n = texture(noise, c * 3.0 + vec2(t * 0.05, -t * 0.04)).r;
	float ring = smoothstep(0.35, 0.0, abs(fract(r * ring_count - t * speed) - 0.5) - 0.12);
	float body = smoothstep(1.0, 0.25, r);
	float a = clamp((body * 0.55 + ring * body) * smoothstep(0.35, 0.7, n + 0.25), 0.0, 1.0) * (1.0 - smoothstep(0.85, 1.0, r));
	ALBEDO = foam_color.rgb;
	ALPHA = a * opacity;
}
