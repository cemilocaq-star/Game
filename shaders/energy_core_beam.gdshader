shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// The Energy Core's light column: two crossed vertical quads (UV.x across, UV.y 0 = base, 1 = top). It is ALPHA-blended, not
// additive: additive light disappears against the bright sand and sky of a daytime map, a saturated tinted column does not.
// It rises above low walls and crates, which is what makes the core findable from 20-40 m. Depth-tested, so walls hide it.
uniform vec3 tint : source_color = vec3(1.0, 0.3, 0.12);
uniform float intensity : hint_range(0.0, 2.0) = 0.6;

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float up = 1.0 - UV.y;
	float body = pow(across, 0.9) * 0.75 + pow(across, 4.0) * 0.6;
	float a = body * pow(up, 0.55) * smoothstep(0.0, 0.12, UV.y); // fades in above the gadget instead of cutting through it
	ALBEDO = mix(tint, vec3(1.0), pow(across, 8.0) * 0.55);
	ALPHA = clamp(a * intensity, 0.0, 0.92);
}
