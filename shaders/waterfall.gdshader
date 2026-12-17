shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded, depth_draw_never;
// A falling sheet of water (IP-6): vertical streaks that run down the mesh (UV.y 0 = top, 1 = bottom), thinner at the
// top, foam-white toward the bottom. Unshaded and shader-only, so desktop and phone draw it the same way.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec4 water_color : source_color = vec4(0.42, 0.78, 0.86, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.99, 1.0, 1.0);
uniform float streaks = 14.0;     // streak columns around/along the sheet
uniform float speed = 1.7;        // texture cycles per second
uniform float opacity = 0.9;
uniform float time_override = -1.0;

void fragment() {
	float t = time_override >= 0.0 ? time_override : TIME;
	vec2 a = vec2(UV.x * streaks, UV.y * 0.55 - t * speed * 0.55);
	vec2 b = vec2(UV.x * streaks * 1.9 + 3.1, UV.y * 0.9 - t * speed * 0.9);
	float n = texture(noise, a).r * 0.6 + texture(noise, b).g * 0.4;
	float mask = smoothstep(0.30, 0.62, n);
	float top = smoothstep(0.0, 0.05, UV.y);
	float foam = smoothstep(0.72, 1.0, UV.y) + smoothstep(0.80, 0.95, n) * 0.5;
	ALBEDO = mix(water_color.rgb, foam_color.rgb, clamp(foam, 0.0, 1.0));
	ALPHA = clamp(mask * 0.8 + 0.2, 0.0, 1.0) * top * opacity;
}
