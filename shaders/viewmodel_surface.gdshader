shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// First-person viewmodel surface (weapon parts and arms). Same flat-colour look as the stock material,
// but the vertex stage draws the mesh with its own field of view and a compressed depth range:
//  * FOV: the camera FOV changes for sprint, slide and aim; the weapon must not stretch or grow with it,
//    so xy is rescaled to a fixed VM_FOV (86 deg = the resting camera FOV, so the resting look is unchanged).
//  * Depth: every vertex is moved to a thin slab 0.06-0.10 m in front of the eye (xy scaled by the same
//    ratio, so the picture does not change). The slab is always nearer than any wall, so the weapon and
//    arms can never be cut by level geometry.
// Keep the two constants identical in weapon_skin.gdshader and viewmodel_arms.gd (tests compare them).
const float VM_FOV_COT = 1.0724; // 1 / tan(43 deg)
const float VM_DEPTH_BASE = 0.06;
const float VM_DEPTH_SLOPE = 0.04;

uniform vec4 albedo : source_color = vec4(0.6, 0.6, 0.6, 1.0);
uniform float roughness_amount = 0.5;
uniform float metallic_amount = 0.0;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = max(-v.z, 0.001);
	float squashed = VM_DEPTH_BASE + min(d, 1.5) * VM_DEPTH_SLOPE;
	float s = squashed / d;
	POSITION = PROJECTION_MATRIX * vec4(v.xy * (VM_FOV_COT / abs(PROJECTION_MATRIX[1][1])) * s, -squashed, 1.0);
}

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness_amount;
	METALLIC = metallic_amount;
}
