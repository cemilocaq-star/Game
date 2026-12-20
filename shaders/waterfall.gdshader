shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded, depth_draw_never;
// A falling sheet of water (IP-6, second pass): vertical streaks that run down the mesh (UV.y 0 = top, 1 = bottom), thinner at the
// top, foam-white toward the bottom, with bright glints on the fastest streaks and a denser, whiter edge where the sheet is seen
// side-on (a silhouette rim, the cheap look of water that is thick edge-on). Unshaded and shader-only, so desktop and phone draw it
// the same way; no screen or depth reads.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec4 water_color : source_color = vec4(0.36, 0.76, 0.88, 1.0);
uniform vec4 deep_color : source_color = vec4(0.12, 0.50, 0.70, 1.0);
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
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.0);
	float foam = smoothstep(0.70, 1.0, UV.y) + smoothstep(0.80, 0.95, n) * 0.45 + rim * 0.35;
	vec3 body = mix(deep_color.rgb, water_color.rgb, smoothstep(0.1, 0.9, n));
	vec3 colour = mix(body, foam_color.rgb, clamp(foam, 0.0, 1.0));
	colour += vec3(0.22) * smoothstep(0.86, 0.97, n);
	ALBEDO = colour;
	ALPHA = clamp(mask * 0.8 + 0.2 + rim * 0.25, 0.0, 1.0) * top * opacity;
}
