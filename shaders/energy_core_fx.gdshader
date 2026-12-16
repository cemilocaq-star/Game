shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Cheap light for the Energy Core: no dynamic light is needed on phones.
//   kind 0: camera-facing soft glow (a radial falloff on one quad)
//   kind 1: flat ring on the ground; `fill` (0..1) is the arc drawn clockwise from the top, so plant and defuse
//           progress read from far away.
uniform int kind = 0;
uniform vec3 tint : source_color = vec3(1.0, 0.45, 0.15);
uniform float intensity : hint_range(0.0, 2.0) = 0.5;
uniform float fill : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	if (kind == 0) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	}
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	float d = length(p) * 2.0;
	float a = 0.0;
	if (kind == 0) {
		a = pow(clamp(1.0 - d, 0.0, 1.0), 2.4);
	} else {
		float band = smoothstep(0.78, 0.84, d) * (1.0 - smoothstep(0.93, 0.99, d));
		float angle = fract((atan(p.x, -p.y)) / 6.2831853 + 1.0);
		float arc = step(angle, fill);
		float faint = 0.18;
		a = band * mix(faint, 1.0, arc);
	}
	ALBEDO = tint * a * intensity;
	ALPHA = clamp(a * intensity, 0.0, 1.0);
}
