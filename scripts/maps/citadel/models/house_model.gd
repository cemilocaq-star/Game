extends RefCounted
## Two-storey house with balcony. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const DOOR_FRAME_MODEL := preload("res://scripts/maps/citadel/models/door_frame_model.gd")
const WINDOW_MODEL := preload("res://scripts/maps/citadel/models/window_model.gd")

## Two-storey house. Front faces +z when face > 0 else -z. Ground floor is a solid block or an enterable
## room (front + back door), the roof of the ground floor is a balcony at y 3.2 reached by a ramp from the west.
static func build(nm: String, x0: float, z0: float, w: float, d: float, face: float, wall_color: Color, roof_color: Color, enter: bool) -> void:
	var cx := x0 + w * 0.5
	var cz := z0 + d * 0.5
	var zf := z0 + d if face > 0.0 else z0
	var zb := z0 if face > 0.0 else z0 + d
	if enter:
		var doors_f: Array = [Vector3(cx, 1.9, 2.5)]
		var doors_b: Array = [Vector3(cx + 1.2, 1.7, 2.4)]
		K._wall(nm + "F", true, zf, x0, x0 + w, 0.4, 0.0, 2.8, wall_color, doors_f)
		K._wall(nm + "B", true, zb, x0, x0 + w, 0.4, 0.0, 2.8, wall_color, doors_b)
		K._wall(nm + "W", false, x0, z0 - 0.2, z0 + d + 0.2, 0.4, 0.0, 2.8, wall_color)
		K._wall(nm + "E", false, x0 + w, z0 - 0.2, z0 + d + 0.2, 0.4, 0.0, 2.8, wall_color)
		K._b(nm + "Fl", Vector3(w + 0.4, 0.4, d + 0.4), Vector3(cx, 3.0, cz), wall_color)
		CRATE_MODEL.crate(nm + "Cr", x0 + 1.1, cz)
	else:
		K._b(nm + "G", Vector3(w, 3.2, d), Vector3(cx, 1.6, cz), wall_color)
	var bz := zf + face * 0.8
	K._b(nm + "PlankBal", Vector3(w + 0.4, 0.4, 1.6), Vector3(cx, 3.0, bz), K.C_WOOD)
	K._b(nm + "Rail", Vector3(w + 0.4, 0.9, 0.16), Vector3(cx, 3.65, zf + face * 1.52), K.C_WOOD_D)
	var ud := d * 0.62
	var uz := zb + face * ud * 0.5
	K._b(nm + "Up", Vector3(w, 3.0, ud), Vector3(cx, 4.7, uz), wall_color.lightened(0.08))
	K._ramp(nm + "Rp", Vector3(x0 - 6.2, 0.0, bz), Vector3(x0 - 0.2, 3.2, bz), 1.5, 0.5, K.C_STONE_D)
	if K._full:
		K._prism(nm + "Roof", Vector3(w + 0.9, 1.7, ud + 0.9), Vector3(cx, 7.05, uz), roof_color)
		K._b(nm + "Ch", Vector3(0.7, 1.8, 0.7), Vector3(x0 + 0.9, 7.0, uz), K.C_STONE_D, false)
		var lit := (int(absf(x0) + absf(z0))) % 2 == 0
		var front_z := zb + face * (ud + 0.03)
		var back_z := zb - face * 0.03
		for k in range(2):
			var upper_x := x0 + w * (0.25 + 0.5 * float(k))
			var lower_x := x0 + w * (0.2 + 0.6 * float(k))
			WINDOW_MODEL.build("%sWf%d" % [nm, k], Vector3(upper_x, 4.7, front_z), true, lit)
			WINDOW_MODEL.build("%sWb%d" % [nm, k], Vector3(upper_x, 4.7, back_z), true, not lit)
			WINDOW_MODEL.build("%sWg%d" % [nm, k], Vector3(lower_x, 1.5, zf + face * 0.03), true, lit)
			K._b("%sSillF%d" % [nm, k], Vector3(1.35, 0.1, 0.22), Vector3(upper_x, 3.9, front_z + face * 0.08), K.C_STONE, false)
			K._b("%sSillB%d" % [nm, k], Vector3(1.35, 0.1, 0.22), Vector3(upper_x, 3.9, back_z - face * 0.08), K.C_STONE, false)
			K._b("%sSillG%d" % [nm, k], Vector3(1.35, 0.1, 0.22), Vector3(lower_x, 0.72, zf + face * 0.11), K.C_STONE, false)
			K._b("%sLintF%d" % [nm, k], Vector3(1.4, 0.14, 0.2), Vector3(upper_x, 5.55, front_z + face * 0.06), K.C_STONE_D, false)
		K._b(nm + "Plinth", Vector3(w + 0.2, 0.4, d + 0.2), Vector3(cx, 0.2, cz), K.C_STONE_D, false)
		K._b(nm + "Belt", Vector3(w + 0.2, 0.2, d + 0.2), Vector3(cx, 3.3, cz), K.C_STONE_D, false)
		K._b(nm + "Corn", Vector3(w + 0.3, 0.22, ud + 0.3), Vector3(cx, 6.05, uz), K.C_STONE_D, false)
		K._b(nm + "Ridge", Vector3(0.22, 0.18, ud + 1.0), Vector3(cx, 7.9, uz), K.C_WOOD_D, false)
		K._b(nm + "Gutter", Vector3(0.1, 3.2, 0.1), Vector3(x0 + w + 0.05, 1.6, zf + face * 0.05), K.C_IRON, false)
		K._b(nm + "FlBox", Vector3(w * 0.55, 0.3, 0.35), Vector3(cx, 4.25, zf + face * 1.52), K.C_WOOD_D, false)
		var blossoms: Array[Color] = [K.C_TERRA, K.C_OCHRE, K.C_CREAM, K.C_TERRA]
		for k in range(4):
			K._b("%sBlos%d" % [nm, k], Vector3(0.22, 0.22, 0.22), Vector3(cx + (float(k) - 1.5) * w * 0.14, 4.5, zf + face * 1.52), blossoms[k], false)
		if enter:
			DOOR_FRAME_MODEL.build(nm + "Door", cx, zf + face * 0.22, 1.9, 2.5, true)
		K._b(nm + "ChCap", Vector3(0.95, 0.2, 0.95), Vector3(x0 + 0.9, 8.0, uz), K.C_STONE, false)
		var sign_colors: Array[Color] = [K.C_TEAL, K.C_TERRA, K.C_OCHRE]
		var sign_x := x0 + w * 0.8
		K._b(nm + "SignBd", Vector3(0.08, 0.55, 0.9), Vector3(sign_x, 2.45, zf + face * 1.05), sign_colors[int(absf(x0 + z0)) % 3], false)
		for k in range(2):
			K._b("%sSignCh%d" % [nm, k], Vector3(0.04, 0.45, 0.04), Vector3(sign_x, 2.9, zf + face * (0.78 + 0.54 * float(k))), K.C_IRON, false)
