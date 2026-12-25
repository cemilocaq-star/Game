shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// The Energy Core gadget in ONE material. Per-vertex data from scripts/objective/energy_core_model.gd:
//   COLOR.rgb  base colour            COLOR.a   roughness (plastic 0.35, rubber 0.9, metal 0.4)
//   UV.x       emissive group         UV.y      seven-segment bit (group 5 only)
//   UV2.x      metallic
// Groups: 0 none, 1 red LED, 2 green LED, 3 blue LED, 4 screen backing, 5 seven-segment cell.
// Everything that animates is a uniform set by scripts/objective/energy_core_visual.gd from the server's bomb state.
uniform vec3 leds = vec3(0.0);              // brightness 0..1 of the red, green and blue LED groups
uniform int segments_mask = 0;              // bit n = segment (n % 7) of digit (n / 7) is lit
uniform float screen_glow : hint_range(0.0, 1.0) = 1.0;
uniform float emission_boost : hint_range(0.0, 6.0) = 2.6;
uniform vec3 screen_color : source_color = vec3(1.0, 0.62, 0.12);
varying flat float emissive_group;
varying flat float segment_bit;

void vertex() {
	emissive_group = UV.x;
	segment_bit = UV.y;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = clamp(COLOR.a, 0.05, 1.0);
	METALLIC = UV2.x;
	float strength = 0.0;
	vec3 glow = vec3(0.0);
	int group = int(emissive_group + 0.5);
	if (group == 1) {
		strength = leds.x;
		glow = vec3(1.0, 0.16, 0.10);
	} else if (group == 2) {
		strength = leds.y;
		glow = vec3(0.20, 1.0, 0.30);
	} else if (group == 3) {
		strength = leds.z;
		glow = vec3(0.20, 0.55, 1.0);
	} else if (group == 4) {
		strength = 0.035 * screen_glow;
		glow = screen_color;
	} else if (group == 5) {
		int bit_index = int(segment_bit + 0.5);
		bool lit = ((segments_mask >> bit_index) & 1) == 1;
		strength = lit ? screen_glow : 0.025;
		glow = screen_color;
	}
	EMISSION = glow * strength * emission_boost;
}
