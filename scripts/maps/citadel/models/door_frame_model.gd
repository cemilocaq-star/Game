extends RefCounted
## Door frame: two posts and a lintel. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

## Door frame: two posts and a lintel. `faces_z` doors sit in walls that run along x.
static func build(nm: String, a: float, b_pos: float, width: float, height: float, faces_z: bool) -> void:
	if not K._full:
		return
	var half := width * 0.5 + 0.08
	if faces_z:
		K._b(nm + "L", Vector3(width + 0.4, 0.2, 0.16), Vector3(a, height + 0.1, b_pos), K.C_WOOD_D, false)
		K._b(nm + "P0", Vector3(0.16, height, 0.16), Vector3(a - half, height * 0.5, b_pos), K.C_WOOD_D, false)
		K._b(nm + "P1", Vector3(0.16, height, 0.16), Vector3(a + half, height * 0.5, b_pos), K.C_WOOD_D, false)
	else:
		K._b(nm + "L", Vector3(0.16, 0.2, width + 0.4), Vector3(a, height + 0.1, b_pos), K.C_WOOD_D, false)
		K._b(nm + "P0", Vector3(0.16, height, 0.16), Vector3(a, height * 0.5, b_pos - half), K.C_WOOD_D, false)
		K._b(nm + "P1", Vector3(0.16, height, 0.16), Vector3(a, height * 0.5, b_pos + half), K.C_WOOD_D, false)
